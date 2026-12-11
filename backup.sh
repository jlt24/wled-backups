#!/usr/bin/env bash

set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$BASE_DIR/controllers.conf"

log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

# Prevent overlapping executions.
exec 9>"$BASE_DIR/backup.lock"

if ! flock -n 9; then
    log "ERROR: Another backup is already running."
    exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
    log "ERROR: Controller configuration not found."
    exit 1
fi

# Prevent automated backups from running on development branches.
current_branch=$(git -C "$BASE_DIR" branch --show-current)

if [[ "$current_branch" != "main" ]]; then
    log "ERROR: Backup requires the main branch."
    log "Current branch: ${current_branch:-detached HEAD}"
    exit 1
fi

backup_controller() {
    local name="$1"
    local ip="$2"
    local dest="$BASE_DIR/controllers/$name"
    local raw formatted count

    mkdir -p "$dest" || return 1

    raw=$(mktemp "$dest/.presets.XXXXXX.tmp") || return 1
    formatted="${raw}.formatted.tmp"

    log "Backing up $name ($ip)"

    if ! curl -fsS \
        --connect-timeout 5 \
        --max-time 15 \
        --retry 3 \
        --retry-delay 2 \
        --retry-all-errors \
        "http://$ip/presets.json" \
        -o "$raw"; then

        log "ERROR: $name is unavailable. Previous backup retained."
        rm -f "$raw"
        return 1
    fi

    if ! jq -e -s '
        length == 1 and
        (.[0] |
            type == "object" and
            (del(.["0"]) | length > 0) and
            all(to_entries[];
                (.key | test("^[0-9]+$")) and
                (.value | type == "object")
            )
        )
    ' "$raw" >/dev/null; then

        log "ERROR: Invalid or empty presets for $name."
        rm -f "$raw"
        return 1
    fi

    if ! jq -S . "$raw" > "$formatted"; then
        log "ERROR: JSON formatting failed for $name."
        rm -f "$raw" "$formatted"
        return 1
    fi

    count=$(jq 'del(.["0"]) | length' "$formatted")

    if [[ -f "$dest/presets.json" ]] &&
       cmp -s "$formatted" "$dest/presets.json"; then

        log "UNCHANGED: $name ($count presets)"
        rm -f "$formatted"
    else
        if ! mv "$formatted" "$dest/presets.json"; then
            log "ERROR: Unable to save backup for $name."
            rm -f "$raw" "$formatted"
            return 1
        fi

        log "SUCCESS: $name ($count presets backed up)"
    fi

    rm -f "$raw"

    # Generate individual presets and the shareable index.
    local export_result

    if export_result=$("$BASE_DIR/export-presets.sh" "$dest/presets.json" 2>&1); then
        log "EXPORT: $export_result"
    else
        log "ERROR: Individual preset export failed for $name."
        log "$export_result"
        return 1
    fi

    return 0
}

success=0
failed=0

log "Starting WLED backup"

while IFS='|' read -r name ip || [[ -n "$name" ]]; do

    [[ -z "$name" || "$name" == \#* ]] && continue

    if [[ ! "$name" =~ ^[a-zA-Z0-9_-]+$ || -z "$ip" ]]; then
        log "ERROR: Invalid controller configuration: $name"
        failed=$((failed + 1))
        continue
    fi

    if backup_controller "$name" "$ip"; then
        success=$((success + 1))
    else
        failed=$((failed + 1))
    fi

done < "$CONFIG_FILE"

log "Backup complete: $success successful, $failed failed"

# Commit and push backups.
git_failed=0

if ! git -C "$BASE_DIR" add -- controllers/; then
    log "ERROR: Git staging failed."
    git_failed=1
else
    if ! git -C "$BASE_DIR" diff --cached --quiet; then
        if git -C "$BASE_DIR" commit \
            -m "WLED backup $(date '+%Y-%m-%d %H:%M:%S')" \
            -- controllers/; then
            log "SUCCESS: Backup changes committed."
        else
            log "ERROR: Git commit failed."
            git_failed=1
        fi
    else
        log "GIT: No backup changes to commit."
    fi
fi

# Push even when no new changes exist, in case a previous push failed.
if (( git_failed == 0 )); then
    if git -C "$BASE_DIR" push origin main; then
        log "SUCCESS: GitHub synchronization complete."
    else
        log "ERROR: GitHub push failed. Local backups retained."
        git_failed=1
    fi
fi

if (( failed > 0 || success == 0 || git_failed > 0 )); then
    exit 1
fi

exit 0
