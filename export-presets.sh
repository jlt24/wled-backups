#!/usr/bin/env bash

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 /path/to/presets.json" >&2
    exit 1
fi

source_file="$1"

if [[ ! -f "$source_file" ]]; then
    echo "ERROR: Preset file not found: $source_file" >&2
    exit 1
fi

# Validate the source before modifying existing exports.
if ! jq -e -s '
    length == 1 and
    (.[0] |
        type == "object" and
        (del(.["0"]) | length > 0) and
        all(to_entries[];
            (.key | test("^(0|[1-9][0-9]{0,2})$")) and
            (.key | tonumber <= 250) and
            (.value | type == "object")
        )
    )
' "$source_file" >/dev/null; then
    echo "ERROR: Invalid or empty preset file." >&2
    exit 1
fi

base_dir="$(cd "$(dirname "$source_file")" && pwd)"
controller="$(basename "$base_dir")"
output_dir="$base_dir/individual"
temp_dir="$(mktemp -d "$base_dir/.individual.XXXXXX")"
old_dir=""

cleanup() {
    if [[ -n "$old_dir" && -d "$old_dir" ]]; then
        if [[ ! -e "$output_dir" ]]; then
            mv -- "$old_dir" "$output_dir"
        fi
    fi

    if [[ -d "$temp_dir" ]]; then
        rm -rf -- "$temp_dir"
    fi
}

trap cleanup EXIT

index="$temp_dir/README.md"

cat > "$index" <<INDEX
# $controller — Individual WLED Presets

Automatically generated from the controller's preset backup.

Each JSON file contains one complete preset object.

Playlists reference other preset IDs. Those dependencies
may need to be imported or remapped before use.

| ID | Name | Type | Dependencies | JSON |
|---:|---|---|---|---|
INDEX

entries=$(jq -c '
    to_entries
    | map(select(.key != "0"))
    | sort_by(.key | tonumber)
    | .[]
' "$source_file")

preset_filename() {
    local id="$1"
    local name="$2"
    local slug padded_id

    slug=$(printf '%s' "$name" |
        tr '\r\n' '  ' |
        LC_ALL=C tr '[:upper:]' '[:lower:]' |
        LC_ALL=C sed -E '
            s/[^a-z0-9]+/-/g
            s/^-+//
            s/-+$//
        ' |
        cut -c1-100 |
        sed 's/-*$//')

    [[ -n "$slug" ]] || slug="unnamed"

    printf -v padded_id '%03d' "$((10#$id))"
    printf '%s-%s.json\n' "$padded_id" "$slug"
}

count=0

while IFS= read -r entry; do

    id=$(jq -r '.key' <<< "$entry")

    name=$(jq -r '
        .value.n
        | if type == "string" and length > 0
          then .
          else "Unnamed"
          end
    ' <<< "$entry")

    filename=$(preset_filename "$id" "$name")

    jq -S '.value' <<< "$entry" > "$temp_dir/$filename"

    if jq -e '.value | has("playlist")' \
        <<< "$entry" >/dev/null; then

        preset_type="Playlist"

        dependencies=$(jq -r '
            .value.playlist |
            [
                (.ps // [])[],
                (.end // 0)
            ]
            | map(select(type == "number" and . > 0 and . <= 250 and . == floor))
            | unique
            | map(tostring)
            | join(", ")
        ' <<< "$entry")

        if [[ -n "$dependencies" ]]; then
            dependency_links=""

            for dep in ${dependencies//,/}; do
                dep_name=$(jq -r --arg id "$dep" '
                    .[$id].n
                    | if type == "string" and length > 0
                      then .
                      else "Unnamed"
                      end
                ' "$source_file")

                dep_filename=$(preset_filename "$dep" "$dep_name")

                if jq -e --arg id "$dep" 'has($id)' \
                    "$source_file" >/dev/null; then
                    link="[$dep](${dep_filename})"
                else
                    link="$dep (missing)"
                fi

                if [[ -n "$dependency_links" ]]; then
                    dependency_links+=", "
                fi

                dependency_links+="$link"
            done

            dependencies="$dependency_links"
        else
            dependencies="—"
        fi

    else
        preset_type="Preset"
        dependencies="—"
    fi

    display_name=$(printf '%s' "$name" |
        tr '\r\n' '  ' |
        sed -e 's/&/\&amp;/g' \
            -e 's/</\&lt;/g' \
            -e 's/>/\&gt;/g' \
            -e 's/|/\&#124;/g' \
            -e 's/\\/\\\&#92;/g' \
            -e 's/\*/\&#42;/g' \
            -e 's/_/\&#95;/g' \
            -e 's/\[/\&#91;/g' \
            -e 's/\]/\&#93;/g' \
            -e 's/`/\&#96;/g' \
            -e 's/~/\&#126;/g')

    printf '| %s | %s | %s | %s | [%s](%s) |\n' \
        "$id" "$display_name" "$preset_type" \
        "$dependencies" "$filename" "$filename" >> "$index"

    count=$((count + 1))

done <<< "$entries"

# Avoid replacing an identical collection.
if [[ -d "$output_dir" ]] &&
   diff -qr "$temp_dir" "$output_dir" >/dev/null; then

    echo "UNCHANGED: $controller ($count individual presets)"
    exit 0
fi

# Retain the previous collection until replacement succeeds.
if [[ -d "$output_dir" ]]; then
    old_dir=$(mktemp -d "$base_dir/.individual-old.XXXXXX")
    rmdir "$old_dir"
    mv -- "$output_dir" "$old_dir"
fi

mv -- "$temp_dir" "$output_dir"

if [[ -n "$old_dir" ]]; then
    rm -rf -- "$old_dir"
    old_dir=""
fi

echo "SUCCESS: $controller ($count individual presets exported)"
