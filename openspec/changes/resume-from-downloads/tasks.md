# Tasks

There are no automatic tests in this repo. "Pretend server" means a small local program,
kept outside the repo, that answers like Plex and records what it is sent. Use a copy of
`clix.sh` and a temporary XDG_CONFIG_HOME with it, never the owner's sign-in. Never print
settings files, header files or raw plex.tv replies.

## 1. Check how Plex behaves

- [ ] 1.1 On the real server, with a title the owner agrees to, verify that stopping partway in another Plex app updates `lastViewedAt`, that the save-progress request sets a position other apps offer, and that mark-watched clears it. Print only those fields. Stop and ask the owner if any of them doesn't hold

## 2. Link downloads to titles

- [x] 2.1 Save a link when a download finishes. Verify for a movie, an episode and a track, names with `/`, `:`, quotes and `&`, and that a failed download or a bad ID saves none
- [x] 2.2 Link an unlinked copy when its title is opened from a library or Continue Watching. Verify an old file gets linked and a working link is never replaced

## 3. Resume from the Downloads menu

- [x] 3.1 Offer Resume and report to Plex for linked movies, episodes and tracks. Verify in a real terminal that they start at the right spot, that the pretend server records the new position, that no position means no question, and that ESC goes back
- [x] 3.2 Play without reporting when the server or title doesn't match. Verify with two pretend servers using the same IDs for different titles, and with a changed `guid`: neither may receive anything for the file
- [x] 3.3 Verify unlinked files play as before, and that no token is in the list of running programs
- [x] 3.4 Describe resuming from the Downloads menu and linking older files in README.md and the built-in help, and verify both match the menu wording

## 4. Open without the server

- [x] 4.1 Show the short menu when the server can't be reached. Verify with Sign in with Plex and a typed-in token: no network, server off, and a login page answering instead. Verify a refused token still acts as before
- [x] 4.2 Add Try Again. Verify it leads to the full menu once the pretend server is back, and to the short menu if not. Verify Help, Quit, ESC and Ctrl+C
- [x] 4.3 Add the short menu to README.md and the built-in help, and verify the wording matches

## 5. Keep and send positions

- [x] 5.1 Keep the position of linked movies and episodes while they play. Verify offline resume, resume after stopping mpv by force, a server that drops out partway, a CLIX folder with a comma and quote in its path, no position under a minute, and none for music
- [x] 5.2 Send kept positions on connecting, and when a file is picked. Verify in the pretend server's record: sent once, marked watched from 90%, kept when sending fails, sent after the file is deleted, and not sent to another server or account
- [x] 5.3 Let the most recent viewing win. Verify watched later elsewhere, finished later elsewhere, watched offline last, never watched in Plex, and no answer from Plex
- [x] 5.4 Remove records of deleted files with nothing waiting to be sent, and verify the others stay
- [x] 5.5 Explain watching offline, when the position is sent and which one wins in README.md and the built-in help, and verify they say the same

## 6. Release checks

- [x] 6.1 Set VERSION to 1.7.0. Verify `bash -n clix.sh` passes, the first line and the VERSION, PLEX_URL and PLEX_TOKEN lines keep their exact form, and both Plex values are blank
- [x] 6.2 Verify updating a copy of 1.6.0 with a typed-in token keeps the token and its downloads play
- [ ] 6.3 On the real server, with titles the owner agrees to: download a movie and an episode, resume each from the Downloads menu, watch one with the network off, reconnect, and verify another Plex app offers the same position

## Workflow follow-up

- Archive the change before merging, so the spec lands with the code.
- Comment on and move ticket #5 (link 134). Ticket #6 (link 135), the website, comes next.
