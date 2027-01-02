# Spec Delta

## Purpose

Lets users play downloaded files and carry on where they stopped, with or without a
connection to their Plex server, without putting a wrong position on any title in Plex.

## ADDED Requirements

### Requirement: Downloads remember their Plex title
When a download finishes, CLIX SHALL remember which title it is and which server it came
from.

#### Scenario: New download
- **WHEN** the user downloads a movie they stopped at 42:10 and picks it in the Downloads menu
- **THEN** "Resume Local File from 42:10" is offered

#### Scenario: Download fails
- **WHEN** a download stops with an error
- **THEN** nothing new is remembered for that file

### Requirement: Resume from the Downloads menu
For a downloaded file with a saved position, the Downloads menu SHALL offer "Resume Local
File from" with that position first, then "Play Local File (from the beginning)". Without a
saved position, the file SHALL play right away. While connected, the position SHALL be the
one Plex has.

#### Scenario: Watched further on a TV
- **WHEN** the user stopped a download at 42:10, watched to 55:00 on a TV, and picks the file
  while connected
- **THEN** "Resume Local File from 55:00" is offered

#### Scenario: Not started
- **WHEN** the user picks a downloaded episode with no saved position
- **THEN** it plays from the beginning without asking

#### Scenario: Backing out
- **WHEN** the user presses ESC at the Resume choices
- **THEN** CLIX returns to the list of downloads and nothing plays

### Requirement: Positions only go to the right title
CLIX SHALL exchange positions for a downloaded file only with the server it came from, and
only while that server still has the same title under the remembered ID. Otherwise the file
SHALL still play, and nothing SHALL be reported to the connected server.

#### Scenario: Connected to another server
- **WHEN** the user downloads from server A, switches to server B and plays the file
- **THEN** it plays, and server B receives no position for it

#### Scenario: ID now belongs to something else
- **WHEN** the server was rebuilt and the remembered ID is now a different title
- **THEN** the file plays and that other title is not changed

### Requirement: Older downloads can be linked
When a title opened from a library or Continue Watching has a downloaded copy with no
remembered title, CLIX SHALL remember the link. It MUST NOT replace a link that still works.
Files without a link SHALL play from the Downloads menu as they did before.

#### Scenario: Linking an old file
- **WHEN** the user opens a movie from its library and CLIX finds a copy downloaded with 1.6.0
- **THEN** that file offers Resume in the Downloads menu from then on

#### Scenario: Old file not linked yet
- **WHEN** the user picks an unlinked file in the Downloads menu
- **THEN** it plays, and nothing is reported to Plex

### Requirement: CLIX opens without the server
When CLIX has a server to connect to, from signing in or a typed-in token, and can't reach
it, CLIX SHALL say so and offer Downloads, Try Again, Help and Quit instead of quitting. Only a clear
refusal from the server or plex.tv SHALL count as an invalid sign-in.

#### Scenario: No network
- **WHEN** the user starts CLIX with no network
- **THEN** the short menu appears and downloaded files play

#### Scenario: Wi-Fi with a login page
- **WHEN** a Wi-Fi login page answers in place of the server
- **THEN** the short menu appears and the user is not asked to sign in to Plex again

#### Scenario: Someone else's server at the same address
- **WHEN** a different Plex server answers at the saved address on another network
- **THEN** the short menu appears and the user's token is not sent to that server

#### Scenario: Try Again works
- **WHEN** the network is back and the user picks Try Again
- **THEN** CLIX connects and shows the full main menu

#### Scenario: Token refused
- **WHEN** the server answers that the token is not valid
- **THEN** CLIX handles it as before and does not show the short menu

### Requirement: Positions are kept while offline
CLIX SHALL keep the position of a linked movie or episode on this computer while it plays,
so it can be resumed when the server can't be reached. Without the server it SHALL offer the
last position CLIX kept. A viewing stopped in its first minute MUST NOT replace an earlier
position.

#### Scenario: Two sittings on a plane
- **WHEN** the user stops a download at 42:10 offline and picks it again offline
- **THEN** "Resume Local File from 42:10" is offered

#### Scenario: Started at home
- **WHEN** the user plays a downloaded movie to 20:00 while connected, then goes offline
- **THEN** "Resume Local File from 20:00" is offered

#### Scenario: Started on a TV, then downloaded
- **WHEN** the user watches to 20:00 on a TV, downloads the movie in CLIX and goes offline
- **THEN** "Resume Local File from 20:00" is offered

#### Scenario: Laptop loses power
- **WHEN** the laptop switches off while a download plays offline
- **THEN** a position from at most 10 seconds before is offered afterwards

#### Scenario: Music
- **WHEN** the user plays a downloaded song offline
- **THEN** no position is kept for it

### Requirement: Offline positions are sent later
When CLIX connects to the server a kept position belongs to, signed in to the same account,
it SHALL send the position to Plex. A title watched to near its end offline SHALL be marked
watched. A position that couldn't be sent SHALL be kept for the next connection.

#### Scenario: Back home
- **WHEN** the user stopped a movie at 42:10 offline and starts CLIX at home
- **THEN** other Plex apps offer to resume it from 42:10

#### Scenario: Finished offline
- **WHEN** the user watched an episode to the end offline and then connects
- **THEN** Plex shows it as watched and it is no longer in progress

#### Scenario: Server drops out during playback
- **WHEN** the server stops answering while a download plays, and the user stops at 50:00
- **THEN** 50:00 is sent the next time CLIX connects

#### Scenario: Different account
- **WHEN** someone signs in with another Plex account before the position is sent
- **THEN** it is not sent to that account

#### Scenario: File deleted before connecting
- **WHEN** the user watches a download offline and deletes it before connecting
- **THEN** its position is still sent

### Requirement: The most recent viewing wins
Before sending a kept position, CLIX SHALL check when Plex last saw the title watched. If
that is later than the offline viewing, CLIX SHALL drop its own position and leave Plex's
unchanged. If CLIX can't get an answer from Plex, it MUST NOT send.

#### Scenario: Watched on a TV afterwards
- **WHEN** the user stops at 42:10 offline, later watches to 1:10:00 on a TV, then opens CLIX
- **THEN** Plex keeps 1:10:00 and CLIX offers 1:10:00

#### Scenario: Finished on a TV afterwards
- **WHEN** the user stops at 42:10 offline, later finishes the movie on a TV, then opens CLIX
- **THEN** the movie stays watched and is not put back in progress

#### Scenario: Watched offline last
- **WHEN** the user stops at 30:00 on a TV, later watches offline to 42:10, then opens CLIX
- **THEN** Plex's position becomes 42:10

#### Scenario: Never watched in Plex
- **WHEN** Plex answers that the title has never been watched
- **THEN** the offline position is sent

### Requirement: Offline watching is explained
The README and built-in help SHALL explain how to watch and resume offline, when the position
is sent to Plex, that the most recent viewing wins, and how to link an older download. The
help SHALL be available without the server.

#### Scenario: Reading the help offline
- **WHEN** the user picks Help in the short menu
- **THEN** the same help opens, including the part about watching offline
