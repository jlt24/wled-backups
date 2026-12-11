# WLED Backups & Preset Collection

Automated, version-controlled backups of WLED controller presets
using Bash, Git, GitHub and systemd.

This repository also provides a browsable collection of individual
WLED presets and playlists that others can download and adapt to
their own lighting installations.

## Browse the Preset Collection

| Controller | Individual Presets | Complete Backup |
|---|---|---|
| Outdoor Dig-Quad | [Browse](controllers/outdoor-dig-quad/individual/README.md) | [JSON](controllers/outdoor-dig-quad/presets.json) |
| Bottles | [Browse](controllers/bottles/individual/README.md) | [JSON](controllers/bottles/presets.json) |
| Dig-Uno | [Browse](controllers/diguno/individual/README.md) | [JSON](controllers/diguno/presets.json) |
| Mancave TV | [Browse](controllers/mancaveTV/individual/README.md) | [JSON](controllers/mancaveTV/presets.json) |
| Mantel | [Browse](controllers/mantel/individual/README.md) | [JSON](controllers/mantel/presets.json) |

Each collection includes an automatically generated index containing:

- Preset ID
- Preset name
- Preset or playlist classification
- Clickable playlist dependencies
- Individual JSON file links

The collections are automatically updated by the backup process.

### Outdoor Dig-Quad Hardware

- Controller: QuinLED Dig-Quad v3
- LED chipset: WS2805
- LED voltage: 24V
- LED count: 168
- LED style: 30mm RGB+CCT pucks
- White channels: Warm white and cool white
- Configured current limit: 20A

The outdoor collection includes holiday lighting effects,
playlists, everyday lighting and accent lighting.

## Using Individual Presets

Individual JSON files contain the complete preset object,
without the surrounding preset ID used in a full presets.json file.

To use an individual preset:

1. Browse the desired controller's preset index.
2. Select the individual JSON file.
3. Use GitHub's Raw or download option to obtain the JSON.
4. Review the preset for hardware compatibility.
5. Back up your existing WLED presets.
6. Create or update a preset using WLED's custom API command
   functionality, where supported by your firmware.

Individual JSON files are not complete WLED preset backup files
and should not be uploaded directly using Restore presets.

Alternatively, an individual preset object can be merged into
an existing presets.json backup under an unused preset ID.

For example, using jq:

```bash
jq --arg id "100" \
   --slurpfile preset downloaded-preset.json \
   '.[$id] = $preset[0]' \
   existing-presets.json > merged-presets.json
```

This example assigns the downloaded preset to ID 100.
Verify that the selected ID is unused before merging.

Review the resulting file before restoring it through WLED.

### Playlists

Playlists reference other presets by their numeric IDs.

The generated indexes include clickable links to the presets
required by each playlist.

When importing a playlist:

- Import its required presets first.
- Preserve their original IDs where possible.
- Otherwise, update the playlist's preset references.
- Review any ending preset reference.
- Resolve any dependencies marked as missing.

Importing a playlist alone does not import its dependencies.

### Compatibility

Presets may require adjustments for different installations,
particularly:

- LED count
- Segment boundaries
- LED color order
- RGB versus RGB+CCT hardware
- WLED firmware versions
- Available effects and palettes
- Playlist dependencies

Review segment boundaries and brightness settings before
activating a downloaded preset.

Back up your existing presets before importing any collection.
Importing a complete presets.json may replace existing presets.

## Automated Backup Features

- Multiple WLED controllers
- Independent backup directories
- Daily automated backups
- JSON validation
- Atomic full backup file replacement
- Connection retries and timeouts
- Protection against empty or invalid backups
- Automatic individual preset exports
- Automatically generated preset indexes
- Clickable playlist dependencies
- Automatic removal of obsolete exports
- Automatic recovery of missing individual exports
- Git commits only when backup or export content changes
- Automatic GitHub synchronization
- Partial failure handling
- Development branch protection
- Historical preset recovery

## Requirements

- Linux
- Bash
- curl
- jq
- git
- flock
- Standard Linux file and text utilities
- systemd for scheduled backups
- GitHub repository with SSH deploy key

Python is not required at runtime.

## Controller Configuration

Create a local controllers.conf file using this format:

```text
# Controller name|IP address
outdoor-dig-quad|192.168.1.100
```

Add one line per controller.

The controllers.conf file is excluded from Git to protect
local network information.

## Repository Structure

```text
wled-backups/
├── backup.sh
├── export-presets.sh
├── controllers.conf          # Local only
├── controllers/
│   └── controller-name/
│       ├── presets.json
│       └── individual/
│           ├── README.md
│           ├── 001-example.json
│           ├── 002-another-preset.json
│           └── 250-playlist.json
├── systemd/
│   ├── wled-backup.service
│   └── wled-backup.timer
└── README.md
```

The complete presets.json file is the authoritative backup.

Individual JSON files and their indexes are generated from
that backup and should not be edited manually.

### Individual Export Naming

Individual files use the following naming convention:

```text
<padded-preset-id>-<sanitized-preset-name>.json
```

For example:

```text
001-solidww.json
040-christmas-1.json
074-labordaypl.json
```

Numeric IDs prevent filename collisions when multiple presets
have the same name.

Renaming or deleting a preset automatically removes its obsolete
export file during the next successful export.

## Automated Backups

Backups run daily at 3:00 AM server local time using:

```text
wled-backup.service
wled-backup.timer
```

Missed scheduled backups are executed when the server
returns online and the timer becomes active.

The backup process requires the main Git branch.
Execution on development branches or a detached HEAD is rejected.

## Manual Backup

```bash
./backup.sh
```

Or through systemd:

```bash
sudo systemctl start wled-backup.service
```

### Manually Regenerate Individual Exports

The standalone exporter can regenerate individual presets
without contacting a WLED controller or pushing to GitHub.

```bash
./export-presets.sh controllers/outdoor-dig-quad/presets.json
```

To regenerate all controller exports:

```bash
for file in controllers/*/presets.json; do
    ./export-presets.sh "$file"
done
```

Avoid running the standalone exporter concurrently with
the automated backup process.

Identical exports are retained without unnecessary replacement.

## Monitoring

View recent backup logs:

```bash
journalctl -u wled-backup.service -n 50
```

Check the next scheduled backup:

```bash
systemctl list-timers wled-backup.timer
```

Check the most recent service result:

```bash
systemctl status wled-backup.service
```

## Failure Handling

Unavailable controllers are retried before being skipped.

Previous valid backups and individual exports are retained
when a controller is unavailable or returns invalid JSON.

Successful controller backups are committed and pushed
even when another controller fails.

Individual preset publishing is secondary to preserving
the authoritative backup.

If individual preset generation fails, a valid full backup
can still be committed and pushed. The service reports a
failure, and the individual collection may temporarily
be out of sync with the authoritative backup.

The next successful backup attempts to regenerate the
individual collection, even when presets.json has not changed.

Temporary backup and export files are excluded from Git.

A nonzero exit code indicates a controller, exporter,
Git or other backup execution failure.

## Historical Recovery

List backup history:

```bash
git log -- controllers/<controller-name>/presets.json
```

Export a historical backup:

```bash
git show <commit>:controllers/<controller-name>/presets.json > restored-presets.json
```

Restore the exported file using the WLED web interface
under Config > Security & Updates > Restore presets.

Back up current presets before restoring historical data.
Restoring presets may replace the controller's existing presets.

Historical individual presets can also be retrieved through
Git history.

## Security

- GitHub repository with preset-only backups
- Dedicated repository-specific SSH deploy key
- Controller addresses excluded from Git
- No inbound network access required
- Temporary backup and export files excluded from Git

When using a public repository, review preset names and contents
for information you do not intend to publish.

## Installing the Automated Backup

1. Fork this repository or create your own independent copy.
2. Clone your repository.
3. Install the required dependencies.
4. Create controllers.conf with your controller addresses.
5. Configure GitHub SSH authentication with write access.
6. Verify that origin points to your own repository.
7. Ensure the main branch is checked out.
8. Test backup.sh manually.
9. Customize the systemd service for your username and path.
10. Install the systemd service and timer.

Example systemd installation:

```bash
sudo cp systemd/wled-backup.service /etc/systemd/system/
sudo cp systemd/wled-backup.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl start wled-backup.service
sudo systemctl enable --now wled-backup.timer
```

## Project Scope

This project intentionally backs up WLED presets and playlists
only. Controller configurations and security credentials are
not collected as separate backup files.

Individual preset exports are derived from the authoritative
controller backups.

## Future Enhancements

- Optional backup failure notifications
- Optional Home Assistant backup health monitoring
- Preset screenshots and effect previews
- Additional hardware compatibility documentation
