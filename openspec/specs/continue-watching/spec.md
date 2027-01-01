# continue-watching Specification

## Purpose

Lets users find what they are in the middle of watching and carry on from where they
stopped, whether they last watched in CLIX or in another Plex app.

## Requirements

### Requirement: Continue Watching list
The main menu SHALL offer Continue Watching, which lists the half-watched movies and
episodes and the next episodes that Plex reports for the signed-in account, across all
libraries and in Plex's order. Each row SHALL show how far in the title is, or that it is
next up.

#### Scenario: Half-watched movie
- **WHEN** the user stopped a 1 hour 30 minute movie at 42:10 and opens Continue Watching
- **THEN** the movie is listed with its year, 42:10 and 1:30:00

#### Scenario: Next episode of a show
- **WHEN** the user finished an episode and has not started the one after it
- **THEN** the next episode is listed with its show, season and episode number, marked as
  next up

#### Scenario: Title with special characters
- **WHEN** the user picks a title containing `|`, `*` or `[ ]`, or one of two titles with
  the same name
- **THEN** the title they picked is the one that opens

### Requirement: Continue Watching stays current
CLIX SHALL ask Plex for the Continue Watching list and a show's next episode each time it
shows them, and not reuse an earlier answer.

#### Scenario: Back from watching
- **WHEN** the user plays a title from Continue Watching, stops further in and returns to
  the list
- **THEN** the list shows the new position

#### Scenario: Finished a title
- **WHEN** the user watches a listed movie to the end and returns to the list
- **THEN** the movie is no longer listed

### Requirement: Empty and failed lists are told apart
CLIX SHALL say so when nothing is in progress, and SHALL show a different message when the
server can't be reached. Both SHALL lead back to the main menu.

#### Scenario: Nothing in progress
- **WHEN** Plex reports no half-watched or next-up titles
- **THEN** CLIX says nothing is in progress and the user can go back

#### Scenario: Server not reachable
- **WHEN** the server doesn't answer
- **THEN** CLIX says it couldn't get the list from the server

### Requirement: Resume a half-watched title
CLIX SHALL offer "Resume from" with the saved position for any movie, episode or music
track Plex has a position for, and playback from Plex SHALL start there. It SHALL be
listed above "Play from Plex". Titles without a saved position SHALL NOT offer it.

#### Scenario: Resuming a movie
- **WHEN** the user picks "Resume from 42:10"
- **THEN** the movie starts at 42:10

#### Scenario: Opened from the library
- **WHEN** the user opens a half-watched episode through TV Shows instead of Continue
  Watching
- **THEN** the same Resume choice is offered

#### Scenario: Not started
- **WHEN** the user opens a movie they haven't started
- **THEN** there is no Resume choice

#### Scenario: Audiobook chapter
- **WHEN** the user opens a track from a library that stores track progress, and Plex has
  a position for it
- **THEN** "Resume from" is offered with that position

#### Scenario: Ordinary song
- **WHEN** the user opens a song Plex has no position for
- **THEN** there is no Resume choice

### Requirement: Resume a downloaded copy
When a title opened from a library or Continue Watching has both a downloaded copy and a
saved position, CLIX SHALL offer "Resume Local File from" with that position as the first
choice, and the downloaded copy SHALL start there.

#### Scenario: Streamed first, downloaded copy later
- **WHEN** the user streamed a movie to 42:10 and opens it again with a downloaded copy
- **THEN** "Resume Local File from 42:10" is the first choice and plays the downloaded copy
  from 42:10

### Requirement: Downloaded copies report to Plex
Playing a downloaded copy opened from a library or Continue Watching SHALL save the
position and watched status to Plex as streaming does. If Plex can't be reached, the file
SHALL still play. Files played from the Downloads menu are not reported.

#### Scenario: Switching back to streaming
- **WHEN** the user stops the downloaded copy at 50:00 and opens the title again
- **THEN** "Resume from 50:00" is offered

#### Scenario: Server goes away
- **WHEN** the server stops answering while a downloaded copy plays
- **THEN** the file keeps playing

### Requirement: Play choices start at the beginning
"Play from Plex" and a title's "Play Local File" SHALL start from the beginning, whatever
position Plex or the player has saved. When a title has a saved position, both SHALL be
labelled "(from the beginning)".

#### Scenario: Starting over
- **WHEN** the user picks "Play from Plex" on a movie with a saved position
- **THEN** the movie starts at 0:00

#### Scenario: Telling the choices apart
- **WHEN** the user opens a title saved at 42:10
- **THEN** the choices include "Resume from 42:10" and "Play from Plex (from the beginning)"

#### Scenario: Nothing saved
- **WHEN** the user opens a title without a saved position
- **THEN** the choice is just "Play from Plex"

#### Scenario: Player remembers its own position
- **WHEN** the user's mpv is set to remember positions and has one for this movie
- **THEN** both Play choices still start at 0:00 and "Resume from" still uses Plex's position

### Requirement: Saved position survives a failed start
CLIX MUST NOT change the position saved in Plex when playback ends before the title has
loaded.

#### Scenario: Quit while loading
- **WHEN** the user resumes a title and quits before the picture appears
- **THEN** the title can still be resumed from the same position

### Requirement: Next episode above the seasons
CLIX SHALL list the next episode Plex reports for a show above that show's seasons, with
its season, episode number, title and any saved position. When Plex reports none, only the
seasons SHALL be listed.

#### Scenario: Carrying on with a show
- **WHEN** the user opens a show whose next episode is season 2 episode 3
- **THEN** S02E03 is the first row, and picking it opens that episode's choices

#### Scenario: Nothing next
- **WHEN** Plex reports no next episode for the show
- **THEN** the list shows only the seasons

### Requirement: Positions and IDs from the server are checked
CLIX SHALL use a saved position, length or item ID from the server only when it is all
digits. An unusable position SHALL be treated as no saved position, and a row with an
unusable ID SHALL be left out.

#### Scenario: Shared server sends a bad position
- **WHEN** a shared server sends a position containing anything but digits
- **THEN** nothing in it is run, and the title is offered without Resume
