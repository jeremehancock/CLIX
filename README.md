<h1><img src="https://raw.githubusercontent.com/jeremehancock/CLIX/main/icons/clix-icon.png" height="50" /> CLIX</h1>

## A Plex Terminal Media Player

CLIX is a powerful command-line interface tool that allows you to browse and play media from your Plex Media Server directly in your terminal. It supports movies, TV shows, and music libraries with an intuitive terminal-based user interface.

*Note: CLIX is for Linux only*

## Features

- Browse and play media directly from your terminal
- Sign in with Plex: no token hunting, and servers shared with you work too
- Shows up in Plex's Now Playing and in Tautulli, and saves your resume point and watched status
- Continue Watching: pick up half-watched movies and episodes where you left off, or go straight to a show's next episode
- Support for Movies, TV Shows, and Music libraries
- Download movies, episodes and music, and watch them with no connection to your server. CLIX keeps your place and tells Plex when you are back
- Fuzzy search functionality for quick media finding
- Intuitive navigation with keyboard controls
- Progress tracking with version checking
- Built-in update mechanism
- Robust error handling and dependency checking

## ❤️ Support this project

[![Buy Me A Coffee](https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png)](https://www.buymeacoffee.com/jeremehancock)

## Screenshots

![Main Menu](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/main.png "Main Menu")

![Continue Watching](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/continue-watching.png "Continue Watching")

![Movies Menu](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/movies.png "Movies Menu")

![TV Shows Menu](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/tv.png "TV Shows Menu")

![Music Menu](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/music.png "Music Menu")

![Help Screen](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/help-screen.png "Help Screen")

![Sign In](https://raw.githubusercontent.com/jeremehancock/CLIX/main/screenshots/sign-in.png "Sign in with Plex")

## Requirements

- A Plex Media Server
- A Plex account (you sign in from CLIX, no token needed)
- curl
- xmlstarlet
- fzf
- mpv
- md5sum

## Installation

### Quick Start

1. Download CLIX:
```bash
mkdir CLIX && cd CLIX && curl -o clix.sh https://raw.githubusercontent.com/jeremehancock/CLIX/main/clix.sh && chmod +x clix.sh && ./clix.sh
```

### Manual Installation

1. Clone the repository:
```bash
git clone https://github.com/jeremehancock/CLIX.git
```

2. Change Directory:
```bash
cd CLIX
```

3. Make the script executable:
```bash
chmod +x clix.sh
```

## Signing In

There is nothing to configure. The first time you run CLIX:

1. CLIX opens your browser to Plex's sign-in page. Sign in and approve CLIX.
   - No desktop (for example over SSH)? CLIX shows a short code instead. Go to [plex.tv/link](https://plex.tv/link) on any device and enter it.
2. Pick your server from the list. Servers friends have shared with you show up too. If you only have one, CLIX picks it for you.
3. CLIX finds the best way to reach the server (home network first, then over the internet; see the [Note](#note) about playing away from home) and remembers everything in `~/.config/clix/config`.

If your server's address changes later, CLIX finds the new one on its own. Use **Switch Server** or **Sign Out** in the main menu (or `-s` and `-o`) at any time.

### Using a token instead

If you prefer the old way, edit the top of the script and fill in both values. CLIX then skips signing in:

```bash
PLEX_URL="http://localhost:32400"  # Your Plex server URL
PLEX_TOKEN=""                      # Your Plex authentication token
```

To find your Plex token, follow the instructions here: [Finding an authentication token](https://support.plex.tv/articles/204059436-finding-an-authentication-token-x-plex-token/)

This is useful if your Plex server has no internet access, since signing in needs to reach plex.tv.

### Upgrading from a version with a typed-in token

Updating keeps your token, so CLIX works exactly as before. The first time the new version starts, it offers once to switch to Sign in with Plex. If you say yes and signing in works, CLIX removes the token from `clix.sh`. If you say no, it won't ask again; run `./clix.sh -l` whenever you want to switch.

Older versions kept a copy of the previous script in a `backups` folder at every update. Those copies could contain your token, so CLIX now deletes them when it starts and no longer makes them. Updates are still safe: the new version is downloaded and checked before it replaces the old one, and if anything is wrong nothing changes.

## Usage

### Basic Usage

```bash
./clix.sh
```

### Command Line Options

```
-h		Show help message
-v		Show version information
-u		Update to latest version
-l		Sign in with Plex (again, or switch from a typed-in token)
-s		Switch to a different Plex server
-o		Sign out of Plex
```

### Navigation Controls

- `↑/↓` - Move up/down in menus
- `Enter` - Select current item
- `ESC` - Go back to previous menu, or quit from the main menu
- `Ctrl+C` - Quit CLIX from any menu, or stop what is playing
- Type to search - Fuzzy finding in any menu

### Menu Structure

1. Main Menu
   - Continue Watching
   - Movies
   - TV Shows
   - Music
   - Downloads
   - Switch Server / Sign Out (when signed in with Plex)
   - Update
   - Help
   - Quit

   If your server can't be reached, there is a shorter menu with Downloads, Try Again, Help and Quit.

2. Library Selection
   - Select your library
   - If there is only one library of the selected library type it will be auto selected

3. Media Selection
   - Movies: Browse and select movie
   - TV Shows: Select show → season → episode (the show's next episode is listed above its seasons)
   - Music: Select artist → album → track

### Resuming

**Continue Watching** in the main menu lists half-watched movies and episodes, and the next episode of shows you are following, from all your libraries.

Anything with a saved position offers these choices, wherever you open it:

- **Resume from ...** streams it from where you stopped, in CLIX or any other Plex app
- **Resume Local File from ...** does the same with your downloaded copy, if you have one
- **Play from Plex (from the beginning)** and **Play Local File (from the beginning)** start over

All of them save your position to Plex as you watch, so you can switch between streaming and a downloaded copy. They also show up in Now Playing and Tautulli.

The **Downloads** menu offers the same for your downloaded files. A file downloaded before CLIX 1.7.0 starts from the beginning there until you open its title once from Movies, TV Shows or Continue Watching. That is how CLIX learns which title it is.

Plex only keeps positions for music in libraries with **Store track progress** turned on, which is meant for things like audiobooks.

### Watching offline

Download what you want to watch before you go. If CLIX can't reach your server it still opens, and your files play from **Downloads**.

- CLIX keeps your position in movies and episodes on your computer, so you can stop and resume while offline.
- The next time it connects to your server, it sends the position to Plex. If you watched to the end, the title is marked as watched.
- The most recent viewing wins. If you watched the same title in another Plex app after you watched it offline, Plex keeps the position from that app and CLIX drops its own.
- Songs and audiobooks don't keep a position while offline.

## Updates

CLIX includes a built-in update mechanism that can be triggered in two ways:
1. Using the Update option in the main menu
2. Running with the -u flag

When updating:
- The latest version is downloaded from the repository and checked before it replaces the current one
- A token typed into the script is carried over
- Permissions are preserved
- Version checking ensures you're always up to date

## Note

CLIX is built for your home network. Away from home, the dependable way is a VPN such as [Tailscale](https://tailscale.com), which puts your computer back on your home network wherever you are.

If you're signed in with Plex and your server has remote access turned on, CLIX will also try that. But it plays the original file without shrinking it, so it needs a fast upload speed at home to play smoothly. The same goes for a server a friend shares with you, which is always reached over the internet.

If you typed a token and server address into the script instead, CLIX only ever uses that address.

## License

[MIT License](LICENSE)

## AI Disclosure

This project was created with the help of AI.
