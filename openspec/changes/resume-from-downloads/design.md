# Design

## Context

See proposal.md for why. What shapes the approach:

- `play_media` already plays a downloaded file and reports it to Plex when given the title's
  ID. The Downloads menu starts mpv directly instead.
- `test_plex_connection` treats any reply that isn't a library list as a refused token, so a
  Wi-Fi login page can lead to "sign in again".
- Downloads are found by listing `downloads/movies`, `shows` and `music`. A folder beside
  those three is never listed.
- Plex gives each title a last-watched time (`lastViewedAt`).

## Goals / Non-Goals

**Goals:**
- One way of saving positions that covers offline, a server dropping out and a power loss.

**Non-Goals:**
- Browsing libraries offline.
- Keeping positions for streams, or offline positions for music. Plex only keeps music
  positions in some libraries, and a song resuming at 1:30 would be a nuisance.
- Learning offline about viewings on other devices. That isn't possible without the server.

## Decisions

**Keep small text files in `downloads/.clix`.** Each is named with the md5 of the download's
path inside the downloads folder, so odd characters don't matter and moving the whole CLIX
folder keeps the links. There are two per download:
- the link: path, type, server, Plex ID and the title's `guid`
- the position, one per account: server, ID, `guid`, position, length, when, and whether Plex has it

Two files mean the Lua script only writes the second. They are written to a temporary name
and then moved, and read as text, never run. Putting the ID in the file name was rejected: it
would break matching by name. One shared index was rejected: one bad write would lose it all.

**Check the server and the `guid`, not just the ID.** IDs are only unique within one server,
and a rebuilt server can hand them out again. The `guid` names the actual title. With Sign
in with Plex, the server's identity is the one plex.tv gave. With a typed-in token, it is
what the server reports about itself.

**Know whose position it is.** With Sign in with Plex, CLIX saves the account's number from
plex.tv in its settings. With a typed-in token it uses an md5 of the token, so the token
itself isn't stored again. If the account isn't known, a position works offline but isn't
sent.

**The Lua script always writes the position locally for a linked movie or episode.** It does
so every 10 seconds, marked as not sent, and marks it sent when the final report to Plex
succeeds. Offline, it skips the reports. The file path is passed in an environment variable,
because a comma or quote in the CLIX folder's path would break mpv's script options.

**Send when connecting.** This happens after startup, Try Again and Switch Server, and for a
single file when it is picked. CLIX reads the title's details, checks the `guid` and
compares `lastViewedAt` with the saved time. Then it either sends or drops its own. It uses
Plex's own save-progress request, or its mark-watched request from 90%, which is Plex's
default. Sending a playback report instead was rejected: it would show a stream that isn't
happening in Now Playing and Tautulli.

**Judge by when it was watched, not by who got further.** Someone rewatching a movie has an
earlier position that is still the right one.

**Only a 401 or 403 means a refused token.** Everything else that isn't a Plex reply counts
as unreachable and leads to the short menu. With Sign in with Plex, so does a server whose
identity isn't the saved one.

**Keep Plex's position too.** When a title is downloaded or opened while connected, CLIX
keeps the position Plex has, marked as already sent. Otherwise a movie started on a TV
couldn't be resumed on the plane.

**Clean up quietly.** At startup, records for files that no longer exist are removed unless a
position is still waiting to be sent.

## Risks / Trade-offs

- [`lastViewedAt` might not change when another app stops partway, or the save-progress
  request might behave differently than expected] → Both are tested first, in task 1.1. If
  either fails, stop and ask the owner before building the rest.
- [The comparison uses the laptop's clock, so a badly wrong clock can pick the wrong viewing]
  → Accepted. A time in the future is treated as now.
- [Another device is playing the title at the moment CLIX connects] → Its regular reports
  make it the most recent, and it overwrites CLIX's position anyway.
- [Starting without a network takes some seconds while CLIX tries the saved address and
  plex.tv] → CLIX says what it is doing. The existing time limits stay.
- [A renamed file loses its link] → It plays as an unlinked file.
- [Switching from a typed-in token to Sign in with Plex leaves an unsent position unsent]
  → Accepted as rare.

## Migration Plan

Nothing to convert. Older versions ignore `downloads/.clix`, so going back is safe.
