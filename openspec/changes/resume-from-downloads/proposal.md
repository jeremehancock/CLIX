# Proposal

## Why

Files opened from the Downloads menu always start from the beginning, because CLIX only
knows their file names and not which Plex title they are. They also can't be opened at all
without the server: CLIX 1.6.0 quits at startup when it can't reach it, which is exactly
when downloads are most useful.

## What Changes

- **Resume in the Downloads menu.** A downloaded movie or episode with a saved position
  offers "Resume Local File from 42:10" and "Play Local File (from the beginning)". It uses
  the position Plex has, and saves the new one to Plex.
- **CLIX opens without the server.** When the server can't be reached, CLIX says so and
  shows a short menu: Downloads, Try Again, Help, Quit. A refused sign-in still asks the
  user to sign in again.
- **Positions are kept while offline.** A movie or episode watched with no server can be
  resumed while still offline. CLIX sends the position to Plex the next time it connects.
- **The most recent viewing wins.** If Plex says the title was watched somewhere else after
  the offline viewing, CLIX drops its own position and leaves Plex's alone.
- **Older downloads can be linked.** Opening a title from a library or Continue Watching
  links a downloaded copy that has no Plex ID yet. Until then it plays from the beginning.
- The README and built-in help explain resuming, watching offline, when a position is sent
  and which one wins.
- VERSION goes from 1.6.0 to 1.7.0, so installed copies are offered the update. People
  updating from any older version have nothing to do: sign-ins, typed-in tokens and
  downloaded files stay as they are.

## Capabilities

### New Capabilities

- `downloads`: Playing and resuming downloaded files, with or without the server, and
  keeping their positions in step with Plex.

### Modified Capabilities

- `continue-watching`: "Downloaded copies report to Plex" no longer leaves out files played
  from the Downloads menu.

## Impact

- `clix.sh`: startup connection check, main menu, Downloads menu, downloading, the action
  menu for a title, how mpv is started, the Lua script that reports playback, built-in help
  and VERSION.
- `README.md`: features, menu structure, resuming and watching offline.
- A new hidden folder, `downloads/.clix`, with small text files. No tokens are stored there.
- Plex: a request for a title's details when a linked file is picked, and requests to save a
  position or mark a title watched after offline viewing. No new programs are needed.
- Files played from the Downloads menu now appear in Now Playing and Tautulli.
- The website is updated afterwards in ticket #6 (link 135). Its "no network at all" wording
  becomes true.
