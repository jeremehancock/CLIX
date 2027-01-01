# Tasks

There are no automatic tests in this repo. "Pretend server" below means a small local
program, kept outside the repo, that answers like Plex and records what it is sent.
Use a copy of `clix.sh` and temporary settings with it, never the owner's sign-in.

## 1. Resume

- [x] 1.1 Add a helper that turns milliseconds into `42:10` or `1:30:00`, treating anything but digits as no position. Verify with 0, under an hour, over an hour, a leading zero, and text containing a command, which must not run
- [x] 1.2 Offer "Resume from ..." above "Play from Plex" for any movie, episode or track with a saved position, and start mpv there. Verify in a real terminal that a movie, an episode and a track with a position start at the right spot, and that an ordinary song and an unstarted movie don't offer it
- [x] 1.3 Make "Play from Plex" and a title's "Play Local File" start at 0:00 even if mpv has saved its own position. Verify with a temporary mpv setup that has one
- [x] 1.4 Send no report to Plex before mpv knows the position and length. Verify in the pretend server's record that quitting while loading sends nothing, that the first report after resuming isn't 0, and that a normal stop still sends the last position
- [x] 1.5 Play a title's downloaded copy through the same code as streams so it reports to Plex, and offer "Resume Local File from ..." first when there is a position. Verify it starts at the right spot, its position is offered for streaming afterwards, it keeps playing when the pretend server is stopped, and a bad ID plays without reporting
- [x] 1.6 Describe resuming, including downloaded copies and music, in README.md and the built-in help, and verify both match the menu wording

## 2. Continue Watching

- [x] 2.1 Fetch the list uncached, fall back to On Deck, and leave out rows with a bad ID. Verify with the pretend server: both sources, a title with `|`, `*`, `[ ]` and `&`, two titles with the same name, and a bad position and ID
- [x] 2.2 Add the Continue Watching menu and its main menu entry. Verify in a real terminal that picks open the right title, a downloaded movie still offers Play Local File, ESC goes back and Ctrl+C quits
- [x] 2.3 Show different messages for an empty list and a server that doesn't answer. Verify both with the pretend server
- [x] 2.4 Add it to the menu structure and features in README.md and the built-in help, and verify both match the main menu

## 3. Next episode above the seasons

- [x] 3.1 List the show's next episode as the first row of the season menu. Verify in a real terminal: a show with one, a show without one, and that picking a season still works
- [x] 3.2 Mention it in README.md and the built-in help, and verify the wording matches

## 4. Release checks

- [x] 4.1 Set VERSION to 1.6.0. Verify `bash -n clix.sh` passes, the first line and the VERSION, PLEX_URL and PLEX_TOKEN lines keep their exact form, and both Plex values are blank
- [x] 4.2 While a title plays, verify the list of running programs shows no token, for a stream and for a downloaded copy
- [x] 4.3 On the real server, with titles the owner agrees to: resume a movie and an episode, then verify the list shows the new position on return

## Workflow follow-up

- Credit Jared Miller (shmup) and commit 8c61b31 in the pull request.
- Archive the change before merging, so the spec lands with the code.
- Comment on and move ticket #4 (link 133).
