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

- Private GitHub repository
- Dedicated repository-specific SSH deploy key
- Controller addresses excluded from Git
- No inbound network access required
- Public preset sharing will use a separate repository

## Roadmap

- Controller configuration backups
- Backup health monitoring
- Selective preset export utility
- Public preset sharing repository
- Documented disaster recovery procedure
