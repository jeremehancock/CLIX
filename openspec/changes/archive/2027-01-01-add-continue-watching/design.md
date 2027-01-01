# Design

## Context

See proposal.md for why. What shapes the approach:

- While mpv plays, a small Lua script already reports the position to Plex every 10
  seconds and when playback ends. Nothing new is needed to save progress.
- `pick_item` shows `title|ID` rows and carries the ID along with the picked row, so odd
  characters and duplicate names are safe (v1.5.2).
- `handle_media` fetches a title's details from Plex, uncached, each time its action menu
  opens. The saved position (`viewOffset`, in milliseconds) is in that reply.
- Checked on the owner's server with read-only requests: `/hubs/continueWatching` returned
  27 titles in one reply, and `includeOnDeck=1` on a show returned its next episode.

## Goals / Non-Goals

**Goals:**
- Reuse the existing menus, token handling and progress reporting.

**Non-Goals:**
- The fork's own progress saving.
- Resuming from the Downloads menu. It only sees file names, so it doesn't know which Plex
  title a file is. That needs the title's ID saved at download time and has its own ticket.
- Listing music in Continue Watching. Plex's list is for movies and episodes.
- Removing titles from Continue Watching or marking them watched by hand.

## Decisions

**Use Plex's Continue Watching list, with On Deck as a fallback.** `/hubs/continueWatching`
is what Plex's own apps show, so CLIX matches them. When a server answers with an error page,
as the owner's does for a list it doesn't have (404), CLIX asks `/library/onDeck` instead.
An empty list is believed: falling back then could bring back titles the user removed. Building the list from each library was
rejected: slower, and it would differ from other Plex apps.

**Never cache these two answers.** Everything else is kept for an hour, which would show
old positions right after watching. Each costs one small request.

**Put the free text last in each row.** Rows are read as type, ID, position, length, then
the label, so a `|` in a title can't shift the other fields. The fork puts titles in the
middle and looks the pick up again by label, which is the kind of bug v1.5.2 fixed. The
picked ID carries its type (`movie:123`, `episode:456`), so one `pick_item` call is enough,
and in the season menu it tells an episode from a season.

**Movies keep the same `Title (Year)` name as in the library.** That name is how CLIX finds
a downloaded copy. The `[42:10 / 1:30:00]` part is removed before the title is opened.

**Pass the start position to mpv as `--start=<seconds>`.** It is a plain number, not a
secret, so the command line is fine. CLIX also passes `--no-resume-playback` for everything
played from a title's action menu, because mpv can keep its own positions, which would
override the user's choice. The Downloads menu is left as it is.

**Play streams and downloaded copies through the same code.** The action menu knows the
title's Plex ID either way, so the same private settings file and Lua script work for a
local file. Only the file mpv opens differs, and the token header for fetching video is
left out because nothing is fetched. If the server sent an ID that isn't all digits, the
local file plays without reporting instead of being refused.

**Offer music resume only by what Plex returns.** A track has a saved position only when its
library stores track progress, so there is no setting to look up: no position, no choice.

**Report only after mpv knows the length and position.** Today's "stopped" report goes out
even if the file never loaded, with time 0. Skipping it is safe: no "playing" report was
sent either, so Plex has nothing to end.

**Check numbers with a digits-only test before any arithmetic.** Bash can run commands
hidden in text used as a number, and friends' shared servers supply these values.

## Risks / Trade-offs

- [Plex may need a moment to update its list after playback] → mpv already waits for the
  final report before closing. Check this on the real server during testing.
- [Plex ignores very short viewings, so a title stopped in the first minute may not show a
  position] → This is Plex's own rule and matches its other apps.
- [Testing changes real watch history] → Test against a pretend local server first. For the
  final check on the real server, use titles the owner agrees to.
- [Downloaded copies now appear in Now Playing and Tautulli] → Intended, and said in the
  README. The Downloads menu still plays without reporting.
- [If the server is gone, closing a downloaded copy can wait up to 5 seconds for the last
  report] → Accepted. That is the existing time limit.
- [Opening a show makes one extra request] → If it fails, the seasons are still shown.
