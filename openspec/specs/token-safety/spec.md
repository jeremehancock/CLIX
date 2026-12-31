# Token Safety

## Purpose

A Plex token gives access to someone's Plex server or account. CLIX must keep it
from other users of the same computer, and must not let a server it connects to
trick it into running or overwriting things.

## Requirements

### Requirement: Tokens stay out of the process list
CLIX MUST NOT put a Plex token in the arguments of any program it starts, including
curl and mpv, because other users of the computer can see those.

#### Scenario: Playing a movie
- **WHEN** CLIX is playing from Plex and another user lists running programs
- **THEN** no curl or mpv command line contains the token

### Requirement: Token files are private
Files CLIX writes tokens to, other than a `clix.sh` the user typed one into, SHALL be
readable only by that user. Temporary token files SHALL be removed when CLIX exits
normally. CLIX MUST refuse to use a cache folder that is a link or belongs to someone
else.

#### Scenario: Someone else made the cache folder
- **WHEN** CLIX's folder in `/tmp` already exists and belongs to another user
- **THEN** CLIX writes no token there and shows an error

### Requirement: Settings are never run as code
CLIX SHALL read its settings file as plain text, and SHALL remove line breaks from
values it saves so a value can't add settings of its own.

#### Scenario: Shared server with a hostile name
- **WHEN** a friend's server name contains a line break followed by
  `PLEX_URL="http://bad.example"`
- **THEN** the name is saved on one line and the server address isn't changed by it

### Requirement: Server data is checked before use
CLIX SHALL skip server addresses from plex.tv that aren't plain http or https
addresses, SHALL refuse to play an item whose ID isn't all digits, and MUST keep
downloads inside its downloads folder whatever the title is.

#### Scenario: Show titled with dots
- **WHEN** the user downloads an episode of a show titled `..`
- **THEN** the file is saved inside the downloads folder
