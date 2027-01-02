# Spec Delta

## MODIFIED Requirements

### Requirement: Downloaded copies report to Plex
Playing a downloaded copy opened from a library, Continue Watching or the Downloads menu
SHALL save the position and watched status to Plex as streaming does. If Plex can't be
reached, the file SHALL still play. From the Downloads menu this applies to files CLIX can
match to a title on the connected server.

#### Scenario: Switching back to streaming
- **WHEN** the user stops the downloaded copy at 50:00 and opens the title again
- **THEN** "Resume from 50:00" is offered

#### Scenario: Server goes away
- **WHEN** the server stops answering while a downloaded copy plays
- **THEN** the file keeps playing

#### Scenario: Played from the Downloads menu
- **WHEN** the user stops a linked file from the Downloads menu at 50:00 while connected
- **THEN** other Plex apps offer to resume the title from 50:00
