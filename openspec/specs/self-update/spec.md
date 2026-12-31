# Self-Update

## Purpose

CLIX updates itself by replacing its own script. A bad download must never leave
someone with a broken CLIX, and an update must not lose their settings.

## Requirements

### Requirement: Updates are offered only for newer versions
CLIX SHALL compare version numbers by their parts, offer an update only when the
published version is higher, and install it only after the user answers `y`.

#### Scenario: Two-digit version part
- **WHEN** 1.9.0 is installed and 1.10.0 is published
- **THEN** CLIX offers the update

#### Scenario: User presses Enter
- **WHEN** CLIX asks whether to update and the user just presses Enter
- **THEN** the update is cancelled and nothing changes

### Requirement: Downloads are checked before replacing CLIX
CLIX SHALL download the new version to a separate file and replace the script only if
the download finished, starts with `#!/bin/bash`, contains the expected version and
has valid Bash syntax. Otherwise it SHALL leave the installed script unchanged.

#### Scenario: Download is cut off
- **WHEN** the connection drops partway through the download
- **THEN** CLIX says the update failed, removes the partial file and the installed
  script still works

### Requirement: Updates keep the user's setup
An update SHALL carry over an address and token typed into the script, and SHALL keep
the script's file permissions.

#### Scenario: Typed-in token
- **WHEN** someone with a typed address and token updates
- **THEN** the new script contains the same address and token

### Requirement: No old copies are kept
CLIX SHALL NOT keep a copy of the old script when updating, because it could contain a
token. When it starts, it SHALL delete the `.backup` files older versions left in its
`backups` folder, and SHALL leave any other files there alone.

#### Scenario: Other files in the backups folder
- **WHEN** the `backups` folder holds `old.backup` and `notes.txt`
- **THEN** `old.backup` is deleted and `notes.txt` and the folder stay
