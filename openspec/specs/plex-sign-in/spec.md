# Plex Sign-In

## Purpose

CLIX connects to a Plex server either through Sign in with Plex or with a token
typed into `clix.sh`. People should stay connected without looking after tokens or
addresses, and setups that use a typed token must keep working.

## Requirements

### Requirement: Sign in with Plex
When no token is typed into the script and no sign-in is saved, CLIX SHALL start
Sign in with Plex. It SHALL open the browser when there is a desktop, and otherwise
show a code to enter at plex.tv/link.

#### Scenario: First run over SSH
- **WHEN** someone starts CLIX for the first time with no desktop available
- **THEN** CLIX shows a code and the plex.tv/link address, and waits for approval

### Requirement: Choosing a server
After sign-in, CLIX SHALL use the account's only server automatically, or show a
list when there are several, including servers shared by friends. It SHALL try home
network addresses first, then internet addresses, then Plex's relay.

#### Scenario: Backing out of Switch Server
- **WHEN** a connected user opens Switch Server and presses ESC
- **THEN** CLIX stays connected to the server it was already using

### Requirement: Saved sign-ins recover when possible
With Sign in with Plex, CLIX SHALL look for a new address when the saved one stops
responding, and SHALL ask the user to sign in again when plex.tv says the sign-in
was revoked. Being unable to reach plex.tv MUST NOT count as revoked.

#### Scenario: The server's address changed
- **WHEN** the saved address doesn't respond but plex.tv lists a working one
- **THEN** CLIX connects to the new address and remembers it

#### Scenario: Internet is down at home
- **WHEN** plex.tv can't be reached but the saved home server responds and accepts
  the saved token
- **THEN** CLIX starts normally

### Requirement: A typed-in token takes priority
When a token is typed into `clix.sh`, CLIX SHALL use it instead of a saved sign-in,
with `http://localhost:32400` as the address if none is given. It SHALL offer to
switch to Sign in with Plex and SHALL NOT offer again on start after the user says
no.

#### Scenario: User declines to switch
- **WHEN** the user answers `n` to the offer and later starts CLIX again
- **THEN** CLIX uses the typed token and doesn't ask

#### Scenario: Switching fails
- **WHEN** the user agrees to switch but signing in doesn't finish
- **THEN** the typed token stays in `clix.sh` and CLIX keeps using it

#### Scenario: Switching works
- **WHEN** the user agrees to switch and signing in works
- **THEN** CLIX blanks the token and address in `clix.sh`

### Requirement: Signing out
Signing out SHALL erase the saved tokens and server from CLIX's settings. If a token
is typed into `clix.sh`, CLIX SHALL leave it alone and explain how to switch instead.

#### Scenario: Sign out
- **WHEN** someone using Sign in with Plex runs `./clix.sh -o`
- **THEN** the saved tokens are erased and the next start asks them to sign in
