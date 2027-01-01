# Proposal

## Why

CLIX already saves your position to Plex while you watch, but it can't pick up from
there. To finish a half-watched movie you have to find it in the library again, start it
from the beginning and skip forward by hand.

## What Changes

- A **Continue Watching** entry at the top of the main menu. It lists half-watched movies
  and episodes, plus the next episode of shows being followed, from all libraries.
- A **Resume from 42:10** choice on half-watched movies and episodes, wherever they are
  opened from. Music tracks get it too when Plex has a position for them, which it keeps
  only in libraries with "Store track progress" turned on (audiobooks, long mixes).
  Next to it, **Play from Plex (from the beginning)** makes clear that it starts over.
- A downloaded copy opened from its title gets **Resume Local File from 42:10**. Playing
  it now reports to Plex like streaming does, so you can switch between the two. It also
  means local playback started there appears in Now Playing and Tautulli.
- A show's next episode is listed above its seasons.
- Stopping a title before it has loaded no longer tells Plex the position is 0:00. That
  would wipe the saved position that resuming depends on.
- The README and built-in help cover all of this.
- VERSION goes from 1.5.3 to 1.6.0, so installed copies are offered the update. Nothing
  changes in how people sign in, in their settings or in their downloads, and there is
  nothing for them to do after updating from any older version.

Files played from the Downloads menu are not part of this change. CLIX doesn't know which
Plex title they are, and fixing that changes how downloads are saved, so it has its own
ticket.

The idea comes from Jared Miller's (shmup) fork, commit 8c61b31. It is rebuilt on the
current code, not merged, and Jared is credited in the pull request.

## Capabilities

### New Capabilities

- `continue-watching`: Finding half-watched and next-up titles, and resuming them where
  the user left off.

### Modified Capabilities

None. The rules in `token-safety` stay as they are and apply to the new code.

## Impact

- `clix.sh`: main menu, TV show menu, the action menu for a title, how mpv is started for
  streams and for downloaded copies, the
  Lua script that reports playback to Plex, built-in help and VERSION.
- `README.md`: features, menu structure and a short section on resuming.
- Plex: two more read-only requests (the Continue Watching list, and a show's next
  episode). No new programs are needed.
