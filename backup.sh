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

if (( failed > 0 || success == 0 )); then
    exit 1
fi
