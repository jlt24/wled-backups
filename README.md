# WLED Backups

Automated, version-controlled backups of WLED controller presets
using Bash, Git, GitHub and systemd.

## Features

- Multiple WLED controllers
- Independent backup directories
- Daily automated backups
- JSON validation
- Atomic backup file replacement
- Connection retries and timeouts
- Protection against empty or invalid backups
- Git commits only when presets change
- Automatic GitHub synchronization
- Partial failure handling
- Historical preset recovery

## Requirements

- Linux
- Bash
- curl
- jq
- git
- flock
- systemd
- GitHub repository with SSH deploy key

## Controller Configuration

Create a local controllers.conf file using this format:

    # Controller name|IP address
    outdoor-dig-quad|192.168.1.100

Add one line per controller.

The controllers.conf file is excluded from Git to protect
local network information.

Each controller is backed up to:

    controllers/<controller-name>/presets.json

## Automated Backups

Backups run daily at 3:00 AM server local time using:

    wled-backup.service
    wled-backup.timer

Missed scheduled backups are executed when the server
returns online.

## Manual Backup

    ./backup.sh

Or through systemd:

    sudo systemctl start wled-backup.service

## Monitoring

View recent backup logs:

    journalctl -u wled-backup.service -n 50

Check the next scheduled backup:

    systemctl list-timers wled-backup.timer

## Failure Handling

Unavailable controllers are retried before being skipped.

Previous valid backups are retained when a controller
is unavailable or returns invalid JSON.

Successful controller backups are committed and pushed
even when another controller fails.

A nonzero exit code indicates a controller or Git failure.

## Historical Recovery

List backup history:

    git log -- controllers/<controller-name>/presets.json

Export a historical backup:

    git show <commit>:controllers/<controller-name>/presets.json > restored-presets.json

Restore the exported file using the WLED web interface
under Config > Security & Updates > Restore presets.

Back up current presets before restoring historical data.
Restoring presets may replace the controller's existing presets.

## Security

- GitHub repository with preset-only backups
- Dedicated repository-specific SSH deploy key
- Controller addresses excluded from Git
- No inbound network access required

## Preset Collection

This repository also serves as a collection of WLED presets
that others can download and adapt to their installations.

Each controller has its own independent preset collection.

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

### Compatibility

Presets may require adjustments for different installations,
particularly:

- LED count
- Segment boundaries
- LED color order
- RGB versus RGB+CCT hardware
- WLED firmware versions
- Playlist dependencies

Back up your existing presets before importing any collection.
Importing a complete presets.json may replace existing presets.

## Installing the Automated Backup

1. Clone this repository or create your own copy.
2. Install the required dependencies.
3. Create controllers.conf with your controller addresses.
4. Configure GitHub SSH authentication with write access.
5. Test backup.sh manually.
6. Customize the systemd service for your username and path.
7. Install the systemd service and timer.

Example systemd installation:

    sudo cp systemd/wled-backup.service /etc/systemd/system/
    sudo cp systemd/wled-backup.timer /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl start wled-backup.service
    sudo systemctl enable --now wled-backup.timer

## Project Scope

This project intentionally backs up WLED presets and playlists
only. Controller configurations and security credentials are
not collected.

## Future Enhancements

- Optional backup failure notifications
- Optional Home Assistant backup health monitoring
