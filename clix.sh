#!/bin/bash

# CLIX: A Plex Terminal Media Player
# Browse and play Plex media from the command line
#
# Developed by Jereme Hancock
# https://github.com/jeremehancock/CLIX
#
# MIT License
#
# Copyright (c) 2024 Jereme Hancock
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

###################
# Server Settings #
###################

# Leave both blank to use Sign in with Plex (recommended). The first time you
# run CLIX it opens your browser so you can sign in, lets you pick a server,
# and remembers both for next time.
#
# If you would rather enter a token by hand, fill in both. CLIX then uses them
# and skips signing in. If you set only the token, the URL defaults to
# http://localhost:32400.
PLEX_URL=""
PLEX_TOKEN=""

######################
# Directory Settings #
######################

# Resolve the script's own location so downloads and cache do not
# depend on the directory the user happens to launch CLIX from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DOWNLOAD_BASE_DIR="${SCRIPT_DIR}/downloads"
MOVIES_DIR="${DOWNLOAD_BASE_DIR}/movies"
SHOWS_DIR="${DOWNLOAD_BASE_DIR}/shows"
MUSIC_DIR="${DOWNLOAD_BASE_DIR}/music"
CACHE_DIR="/tmp/clix_cache_$(id -u)"

# Small text files that remember which Plex title each download is, and how far
# in you are. The name starts with a dot so it stays out of the way.
RECORDS_DIR="${DOWNLOAD_BASE_DIR}/.clix"

# Where Sign in with Plex saves your sign-in and chosen server.
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/clix"
CONFIG_FILE="${CONFIG_DIR}/config"

########################################################################################################
################################### DO NOT EDIT ANYTHING BELOW #########################################
########################################################################################################

VERSION="1.7.0"

PLEX_TV_API="https://plex.tv/api/v2"

# Filled in by load_credentials. CREDENTIAL_SOURCE is "script" when the user
# typed a token into this file, or "config" when it came from Sign in with Plex.
CREDENTIAL_SOURCE=""
PLEX_CLIENT_ID=""
PLEX_ACCOUNT_TOKEN=""
PLEX_SERVER_ID=""
PLEX_SERVER_NAME=""

# Whose Plex account this is, so a position watched offline is never sent to
# someone else's. Empty until plex.tv has told us.
PLEX_ACCOUNT_ID=""

# True when the server could not be reached, which leaves only the downloads.
OFFLINE=false

#############################
# Sign in with Plex helpers #
#############################

# Read one value from a file of KEY="value" lines. The file is parsed rather
# than sourced so nothing in it can ever run as code.
file_get() {
    local file="$1" key="$2"
    [[ -f "$file" ]] || return 0
    sed -n "s/^${key}=\"\(.*\)\"\$/\1/p" "$file" | tail -n 1
}

config_get() {
    file_get "$CONFIG_FILE" "$1"
}

# Write the current sign-in state to the config file, readable only by the user.
save_config() {
    mkdir -p "$CONFIG_DIR" || return 1
    chmod 700 "$CONFIG_DIR"

    local tmp
    tmp=$(mktemp "${CONFIG_DIR}/config.XXXXXX") || return 1
    chmod 600 "$tmp"

    # Line breaks are removed from every value: a server name containing one
    # (a friend controls their server's name) could otherwise add its own
    # lines to this file.
    local key value
    {
        echo "# CLIX settings, written by CLIX. Use ./clix.sh -o to sign out."
        for key in PLEX_ACCOUNT_TOKEN PLEX_ACCOUNT_ID PLEX_SERVER_ID PLEX_SERVER_NAME PLEX_URL PLEX_TOKEN; do
            value="${!key}"
            printf '%s="%s"\n' "$key" "${value//[$'\n\r']/}"
        done
    } > "$tmp"

    mv "$tmp" "$CONFIG_FILE"
}

load_credentials() {
    ensure_client_id

    # A token typed into the script wins, so existing setups keep working.
    if [[ -n "$PLEX_TOKEN" ]]; then
        CREDENTIAL_SOURCE="script"
        PLEX_URL="${PLEX_URL:-http://localhost:32400}"
        # The server tells us its ID once we connect.
        PLEX_SERVER_ID=""
        PLEX_SERVER_NAME=""
        # There is no account to ask about, so tell typed tokens apart by a
        # one-way fingerprint. The token can't be worked out from it.
        PLEX_ACCOUNT_ID="typed-$(printf '%s' "$PLEX_TOKEN" | md5sum | cut -d' ' -f1)"
        return 0
    fi

    CREDENTIAL_SOURCE="config"
    PLEX_ACCOUNT_TOKEN=$(config_get PLEX_ACCOUNT_TOKEN)
    PLEX_ACCOUNT_ID=$(config_get PLEX_ACCOUNT_ID)
    [[ "$PLEX_ACCOUNT_ID" =~ ^[0-9]+$ ]] || PLEX_ACCOUNT_ID=""
    PLEX_SERVER_ID=$(config_get PLEX_SERVER_ID)
    PLEX_SERVER_NAME=$(config_get PLEX_SERVER_NAME)
    PLEX_URL=$(config_get PLEX_URL)
    PLEX_TOKEN=$(config_get PLEX_TOKEN)
}

# Plex asks every app install for a permanent ID. It is what makes "CLIX" show
# up as one device in Authorized Devices and in the dashboard. It lives in its
# own file so people who typed a token into the script get one too.
ensure_client_id() {
    local id_file="${CONFIG_DIR}/client_id"

    [[ -f "$id_file" ]] && PLEX_CLIENT_ID=$(head -n 1 "$id_file")
    # Earlier test builds kept it in the config file.
    [[ -z "$PLEX_CLIENT_ID" ]] && PLEX_CLIENT_ID=$(config_get PLEX_CLIENT_ID)
    [[ -z "$PLEX_CLIENT_ID" ]] && PLEX_CLIENT_ID=$(cat /proc/sys/kernel/random/uuid)

    if [[ ! -f "$id_file" ]]; then
        mkdir -p "$CONFIG_DIR" && chmod 700 "$CONFIG_DIR"
        echo "$PLEX_CLIENT_ID" > "$id_file"
    fi
}

# The details that identify CLIX to Plex, one header per line. Plex uses them
# to name the device in Authorized Devices and in the dashboard's Now Playing.
plex_client_headers() {
    printf '%s\n' \
        "X-Plex-Product: CLIX" \
        "X-Plex-Version: ${VERSION}" \
        "X-Plex-Client-Identifier: ${PLEX_CLIENT_ID}" \
        "X-Plex-Platform: Linux" \
        "X-Plex-Device: Linux" \
        "X-Plex-Device-Name: CLIX (${HOSTNAME:-Linux})"
}

# Make sure the cache folder exists, belongs to this user and is private.
# It holds the header files below, so nobody else may be able to read it.
prepare_cache_dir() {
    mkdir -p -m 700 "$CACHE_DIR" || return 1
    # The folder lives in the shared /tmp, so refuse one another user made,
    # or a link pointing somewhere else.
    if [[ -L "$CACHE_DIR" || ! -O "$CACHE_DIR" ]]; then
        echo "Error: ${CACHE_DIR} is a link or belongs to another user. Remove it and try again." >&2
        exit 1
    fi
    chmod 700 "$CACHE_DIR"
}

# Write a private file with CLIX's headers plus a token, and print its path.
# curl reads it with -H @file, so the token never appears in the list of
# running programs (where any user on this computer could see it with ps).
# Usage: plex_headers [token] [name]   (token defaults to the server token)
plex_headers() {
    local token="${1-$PLEX_TOKEN}" name="${2:-server}"
    local file="${CACHE_DIR}/.headers_${name}"
    prepare_cache_dir
    (
        umask 077
        plex_client_headers
        [[ -n "$token" ]] && printf 'X-Plex-Token: %s\n' "$token"
    ) > "$file"
    echo "$file"
}

remove_header_files() {
    rm -f "${CACHE_DIR}"/.headers_* 2>/dev/null
}

# Call the plex.tv account service. Usage: plex_tv <METHOD> <path> [token]
plex_tv() {
    local method="$1" path="$2" token="${3:-}"
    curl -s -m 15 -X "$method" \
        -H "Accept: application/xml" \
        -H @"$(plex_headers "$token" plextv)" \
        "${PLEX_TV_API}${path}"
}

xml_value() {
    xmlstarlet sel -T -t -v "$1" 2>/dev/null
}

can_open_browser() {
    [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v xdg-open >/dev/null 2>&1
}

# Sign in with a Plex "PIN": plex.tv gives us a code, the user approves it in
# their browser, and we check back until plex.tv hands us a token.
plex_sign_in() {
    ensure_client_id

    # On a desktop we open the browser with a long, hard to guess code. Over SSH
    # or on a machine with no desktop we use a short code the user can type in
    # at plex.tv/link from any other device.
    local use_browser=false strong=false
    if can_open_browser; then
        use_browser=true
        strong=true
    fi

    local response pin_id pin_code
    response=$(plex_tv POST "/pins?strong=${strong}")
    pin_id=$(echo "$response" | xml_value "/pin/@id")
    pin_code=$(echo "$response" | xml_value "/pin/@code")

    if [[ -z "$pin_id" || -z "$pin_code" ]]; then
        echo "Error: Could not reach plex.tv to start signing in."
        echo "Please check your internet connection and try again."
        return 1
    fi

    clear
    echo "-------------------------------------------------------------------------"
    echo "Sign in with Plex"
    echo "-------------------------------------------------------------------------"
    echo
    if $use_browser; then
        local auth_url="https://app.plex.tv/auth#?clientID=${PLEX_CLIENT_ID}&code=${pin_code}&context%5Bdevice%5D%5Bproduct%5D=CLIX"
        echo "Opening your browser so you can sign in to Plex."
        echo "If it does not open, copy this link into your browser:"
        echo
        echo "  ${auth_url}"
        xdg-open "$auth_url" >/dev/null 2>&1 &
    else
        echo "1. On any phone or computer, go to:  https://plex.tv/link"
        echo "2. Sign in to Plex and enter this code:  ${pin_code}"
    fi
    echo
    echo "Waiting for you to sign in (press Ctrl+C to cancel)..."

    local token="" deadline=$(( $(date +%s) + 600 ))
    while (( $(date +%s) < deadline )); do
        sleep 2
        response=$(plex_tv GET "/pins/${pin_id}")

        # An empty reply is most likely a network hiccup, so keep trying. A
        # reply that is not a pin means plex.tv has thrown the code away.
        [[ -z "$response" ]] && continue
        if [[ -z "$(echo "$response" | xml_value "/pin/@id")" ]]; then
            break
        fi

        token=$(echo "$response" | xml_value "/pin/@authToken")
        [[ -n "$token" ]] && break
    done

    if [[ -z "$token" ]]; then
        echo
        echo "The sign-in code expired before it was used. Please run CLIX again."
        return 1
    fi

    PLEX_ACCOUNT_TOKEN="$token"
    PLEX_ACCOUNT_ID=""
    save_config
    fetch_account
    echo
    echo "Signed in to Plex."
    choose_server
}

# Is this the address of the server we want? Comparing its ID matters away from
# home, where a Wi-Fi login page or somebody else's Plex server can answer at
# the same address.
# Usage: server_responds <address> <token> <server ID>
server_responds() {
    local url="$1" token="$2" server_id="$3" answer
    answer=$(curl -s -m 4 -H @"$(plex_headers "$token" probe)" "${url}/identity" |
        xml_value "/MediaContainer/@machineIdentifier")
    [[ -n "$answer" && "$answer" == "$server_id" ]]
}

is_safe_server_url() {
    # Letters, digits and . : _ - plus [ ] for IPv6 addresses. (In a bracket
    # list, ] must come first to be taken literally.)
    local pattern='^https?://[][A-Za-z0-9.:_-]+/?$'
    [[ "$1" =~ $pattern ]]
}

is_true() {
    [[ "$1" == "1" || "$1" == "true" ]]
}

# Let the user pick one of the servers on their Plex account (including ones
# friends have shared with them), then find an address for it that works from
# this computer.
#
# Usage: choose_server [server_id | --switch]
# With a server_id, that server is reused without showing the menu (used to
# find a new address when the saved one stops working). With --switch (the
# Switch Server option), a lone server that is already in use is reported
# instead of silently reconnecting to it.
#
# Returns 0 on success, 1 on failure or if the user backed out, and 2 if
# plex.tv says the sign-in is no longer valid.
choose_server() {
    local wanted_id="${1:-}"

    echo "Looking for your Plex servers..."
    local response
    response=$(plex_tv GET "/resources?includeHttps=1&includeRelay=1" "$PLEX_ACCOUNT_TOKEN")

    if [[ -z "$response" ]]; then
        echo "Error: Could not reach plex.tv to list your servers."
        return 1
    fi

    if ! echo "$response" | xmlstarlet sel -t -v "count(/resources)" 2>/dev/null | grep -q '^1$'; then
        return 2
    fi

    local servers
    servers=$(echo "$response" | xmlstarlet sel -T -t \
        -m "/resources/resource[contains(@provides,'server')]" \
        -v "@clientIdentifier" -o "|" -v "@name" -o "|" -v "@owned" -n 2>/dev/null)

    if [[ -z "$servers" ]]; then
        echo "No Plex servers were found on this Plex account."
        return 1
    fi

    local server_id=""
    if [[ -n "$wanted_id" ]] && grep -q "^${wanted_id}|" <<< "$servers"; then
        server_id="$wanted_id"
    elif [[ $(wc -l <<< "$servers") -eq 1 ]]; then
        server_id=$(cut -d'|' -f1 <<< "$servers")
        if [[ "$wanted_id" == "--switch" && "$server_id" == "$PLEX_SERVER_ID" ]]; then
            echo
            echo "${PLEX_SERVER_NAME:-This server} is the only Plex server on your account, so there is nothing to switch to."
            echo "Servers you own or that friends share with you will show up here."
            return 1
        fi
    else
        local choice
        choice=$(while IFS='|' read -r id name owned; do
                    if is_true "$owned"; then
                        echo "${id}|${name}"
                    else
                        echo "${id}|${name} (shared with you)"
                    fi
                 done <<< "$servers" |
                 fzf_menu --reverse --delimiter='|' --with-nth=2 \
                     --header="Select your Plex server" --prompt="Search Servers > ")
        server_id=$(cut -d'|' -f1 <<< "$choice")
    fi

    if [[ -z "$server_id" ]]; then
        echo "No server selected."
        return 1
    fi

    local resource="/resources/resource[@clientIdentifier='${server_id}']"
    local server_name server_token
    server_name=$(echo "$response" | xml_value "${resource}/@name")
    server_token=$(echo "$response" | xml_value "${resource}/@accessToken")
    server_token="${server_token:-$PLEX_ACCOUNT_TOKEN}"

    # Build a list of addresses to try, best first: home network, then over the
    # internet, then Plex's relay (slow, but works almost everywhere). For home
    # network addresses we also try plain http on the IP, in case the router
    # blocks the special plex.direct names Plex uses for https.
    local connections local_list="" remote_list="" relay_list=""
    connections=$(echo "$response" | xmlstarlet sel -T -t \
        -m "${resource}/connections/connection" \
        -v "@local" -o "|" -v "@relay" -o "|" -v "@uri" -o "|" -v "@address" -o "|" -v "@port" -n 2>/dev/null)

    local is_local is_relay uri address port
    while IFS='|' read -r is_local is_relay uri address port; do
        # Only accept plain addresses like https://name:32400. The address of
        # a shared server comes from the friend's server, and it is later
        # written into mpv's settings, so anything unusual is skipped.
        is_safe_server_url "$uri" || continue
        if is_true "$is_relay"; then
            relay_list+="${uri}"$'\n'
        elif is_true "$is_local"; then
            local_list+="${uri}"$'\n'
            if [[ "$address" =~ ^[0-9.]+$ && "$port" =~ ^[0-9]*$ ]]; then
                local_list+="http://${address}:${port:-32400}"$'\n'
            fi
        else
            remote_list+="${uri}"$'\n'
        fi
    done <<< "$connections"

    echo "Finding the best way to reach ${server_name}..."
    local candidate found=""
    while read -r candidate; do
        [[ -z "$candidate" ]] && continue
        if server_responds "$candidate" "$server_token" "$server_id"; then
            found="$candidate"
            break
        fi
    done <<< "${local_list}${remote_list}${relay_list}"

    if [[ -z "$found" ]]; then
        echo "Error: Could not reach ${server_name} from this computer."
        echo "Make sure the server is running and that remote access is on if you are away from home."
        return 1
    fi

    PLEX_SERVER_ID="$server_id"
    PLEX_SERVER_NAME="$server_name"
    PLEX_URL="$found"
    PLEX_TOKEN="$server_token"
    save_config
    clear_cache
    echo "Connected to ${server_name}."
    return 0
}

# Ask plex.tv whether our sign-in is still valid. Plex Media Server remembers
# tokens it has already accepted and can keep honouring one for a while after
# it is removed from Authorized Devices, so checking with the server alone is
# not enough. Only a clear "not authorized" counts: if plex.tv cannot be
# reached (no internet, plex.tv down) CLIX carries on with the home server.
account_token_revoked() {
    fetch_account
    [[ $? -eq 2 ]]
}

# Ask plex.tv which account we are signed in to, and remember its number.
# Returns 0 if it answered, 1 if it could not be reached, 2 if the sign-in is
# no longer valid.
fetch_account() {
    local reply code id
    reply=$(curl -s -m 5 -w '\n%{http_code}' -H "Accept: application/xml" \
        -H @"$(plex_headers "$PLEX_ACCOUNT_TOKEN" plextv)" "${PLEX_TV_API}/user")
    code="${reply##*$'\n'}"

    [[ "$code" == "401" ]] && return 2
    [[ "$code" == "200" ]] || return 1

    id=$(xml_value "/user/@id" <<< "${reply%$'\n'*}")
    if [[ "$id" =~ ^[0-9]+$ && "$id" != "$PLEX_ACCOUNT_ID" ]]; then
        PLEX_ACCOUNT_ID="$id"
        save_config
    fi
    return 0
}

sign_in_again() {
    echo "CLIX is no longer signed in to your Plex account"
    echo "(for example, it was removed from Authorized Devices). Please sign in again."
    sleep 3
    plex_sign_in || exit 1
}

# Make sure we have a token and server before starting, signing in if needed.
ensure_credentials() {
    load_credentials
    if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
        # Either way we end up with working credentials: the new sign-in if
        # the switch worked, or the typed token if not.
        offer_sign_in_switch
        return 0
    fi

    if [[ -z "$PLEX_ACCOUNT_TOKEN" ]]; then
        plex_sign_in || exit 1
    elif account_token_revoked; then
        sign_in_again
    elif [[ -z "$PLEX_URL" || -z "$PLEX_TOKEN" ]]; then
        choose_server
        case $? in
            0) ;;
            2) plex_sign_in || exit 1 ;;
            *) exit 1 ;;
        esac
    fi
}

script_token_notice() {
    echo "Your Plex token is typed into clix.sh, so Sign in with Plex is turned off."
    echo "To switch to Sign in with Plex, run: $(script_path) -l"
}

# The full path of this script file.
script_path() {
    echo "${SCRIPT_DIR}/$(basename "${BASH_SOURCE[0]}")"
}

# People who typed a token into the script are offered Sign in with Plex once.
# Saying no is remembered so they are never nagged. Nothing is asked when CLIX
# is not running in a terminal, or when it could not edit its own file anyway.
offer_sign_in_switch() {
    [[ -f "${CONFIG_DIR}/keep_typed_token" ]] && return 0
    [[ -t 0 && -t 1 ]] || return 0
    [[ -w "$(script_path)" ]] || return 0

    clear
    echo "-------------------------------------------------------------------------"
    echo "New in CLIX: Sign in with Plex"
    echo "-------------------------------------------------------------------------"
    echo
    echo "Your Plex token is typed into clix.sh. CLIX can now sign in with your"
    echo "Plex account instead, then remove the token from clix.sh."
    echo "Nothing changes unless signing in works."
    echo
    echo -n "Switch to Sign in with Plex? [Y/n] "
    local answer
    read -r answer

    if [[ "$answer" =~ ^[Nn] ]]; then
        mkdir -p "$CONFIG_DIR" && chmod 700 "$CONFIG_DIR"
        : > "${CONFIG_DIR}/keep_typed_token"
        echo
        echo "OK. CLIX will keep using the token in clix.sh and won't ask again."
        echo "To switch later, run: $(script_path) -l"
        sleep 3
        return 0
    fi

    switch_to_sign_in
}

# Move from a typed token to Sign in with Plex. The script is only edited once
# signing in has worked; if anything fails, the typed token stays in place.
switch_to_sign_in() {
    local typed_url="$PLEX_URL" typed_token="$PLEX_TOKEN"

    # With the typed values set aside, load_credentials reads the saved Sign in
    # with Plex settings. Another copy of CLIX on this computer may already
    # have signed in, in which case there is nothing more to do.
    PLEX_URL=""
    PLEX_TOKEN=""
    load_credentials

    local signed_in=false
    if [[ -n "$PLEX_ACCOUNT_TOKEN" && -n "$PLEX_URL" && -n "$PLEX_TOKEN" ]] && ! account_token_revoked; then
        echo
        echo "Using the Plex sign-in already saved on this computer (${PLEX_SERVER_NAME:-your server})."
        signed_in=true
    elif plex_sign_in; then
        signed_in=true
    fi

    if ! $signed_in; then
        PLEX_URL="$typed_url"
        PLEX_TOKEN="$typed_token"
        load_credentials
        echo
        echo "Switching did not finish, so CLIX will keep using the token in clix.sh for now."
        echo "To try again later, run: $(script_path) -l"
        sleep 3
        return 1
    fi

    set_script_value PLEX_URL "" "$(script_path)"
    set_script_value PLEX_TOKEN "" "$(script_path)"
    rm -f "${CONFIG_DIR}/keep_typed_token"

    echo
    echo "Done. clix.sh no longer contains your Plex token."
    echo "Plex still accepts that old token until you sign out of the device it"
    echo "belongs to in Authorized Devices: https://app.plex.tv/desktop/#!/settings/devices/all"
    echo
    read -r -p "Press Enter to continue..."
    return 0
}

# Versions before 1.5.1 kept a copy of the old script in a "backups" folder
# at every update. Those copies can hold a typed-in Plex token, and they make
# it easy to go back to an older, less secure version, so CLIX no longer keeps
# them. Only CLIX's own *.backup files are deleted; the folder is removed only
# if nothing else is in it.
remove_old_backups() {
    local dir="${SCRIPT_DIR}/backups" file count=0
    [[ -d "$dir" && -O "$dir" ]] || return 0

    for file in "$dir"/*.backup; do
        [[ -f "$file" && -O "$file" ]] || continue
        rm -f -- "$file" && count=$((count + 1))
    done
    rmdir "$dir" 2>/dev/null

    if (( count > 0 )); then
        echo "Removed ${count} old CLIX backup file(s) (they could contain your Plex token)."
    fi
}

switch_server() {
    if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
        script_token_notice
        return 1
    fi

    choose_server --switch
    case $? in
        0) return 0 ;;
        2)
            echo "Your Plex sign-in is no longer valid. Please sign in again."
            sleep 2
            plex_sign_in
            ;;
        *)
            # Backing out keeps the server we already had: choose_server only
            # changes anything once it has connected to a new one.
            return 1
            ;;
    esac
}

sign_out() {
    if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
        script_token_notice
        return 1
    fi

    PLEX_ACCOUNT_TOKEN=""
    PLEX_ACCOUNT_ID=""
    PLEX_SERVER_ID=""
    PLEX_SERVER_NAME=""
    PLEX_URL=""
    PLEX_TOKEN=""
    save_config
    clear_cache

    echo "Signed out of Plex. CLIX will ask you to sign in next time it starts."
    echo "To fully remove CLIX's access, you can also remove it from your Authorized Devices:"
    echo "  https://app.plex.tv/desktop/#!/settings/devices/all"
}

create_download_dirs() {
    mkdir -p "${MOVIES_DIR}"
    mkdir -p "${SHOWS_DIR}"
    mkdir -p "${MUSIC_DIR}"
    mkdir -p "${CACHE_DIR}"
}

clear_cache() {
    rm -rf "${CACHE_DIR:?}"/*
}

get_cache_key() {
    local function_name="$1"
    shift
    local params="$*"
    echo "${function_name}_${params}" | md5sum | cut -d' ' -f1
}

cache_get() {
    local cache_key="$1"
    local cache_file="${CACHE_DIR}/${cache_key}"

    if [[ -f "$cache_file" ]]; then
        local cache_time
        cache_time=$(stat -c %Y "$cache_file")
        local current_time
        current_time=$(date +%s)
        local age=$((current_time - cache_time))

        # Cache expires after 1 hour
        if [[ $age -lt 3600 ]]; then
            cat "$cache_file"
            return 0
        fi
    fi
    return 1
}

cache_set() {
    local cache_key="$1"
    local cache_file="${CACHE_DIR}/${cache_key}"
    cat > "$cache_file"
}

show_version() {
    echo "CLIX v${VERSION}"
    check_version
}

# Compare two semantic version strings (e.g. 1.10.0 vs 1.9.0).
# Returns success only if $1 is strictly newer than $2.
version_gt() {
    [[ "$1" != "$2" ]] &&
        [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" == "$1" ]]
}

check_version() {
    if ! command -v curl &> /dev/null; then
        echo -e "Error: curl is required for version checking"
        return 1
    fi

    local remote_version
    remote_version=$(curl -s https://raw.githubusercontent.com/jeremehancock/CLIX/refs/heads/main/clix.sh | grep "^VERSION=" | cut -d'"' -f2)

    if [[ -z "$remote_version" ]]; then
        echo -e "Error: Could not fetch remote version"
        return 1
    fi

    if version_gt "$remote_version" "$VERSION"; then
        clear_cache
        echo -e "Update available: v$VERSION → v$remote_version"
        echo -e "Use the Update option in the main menu or run with -u to update to the latest version"
        return 0
    fi
}

update_script() {
    if ! command -v curl &> /dev/null; then
        echo -e "Error: curl is required for updating"
        return 1
    fi

    local remote_version
    remote_version=$(curl -s https://raw.githubusercontent.com/jeremehancock/CLIX/refs/heads/main/clix.sh | grep "^VERSION=" | cut -d'"' -f2)

    if [[ -z "$remote_version" ]]; then
        echo -e "Error: Could not fetch remote version"
        return 1
    fi

    if ! version_gt "$remote_version" "$VERSION"; then
        echo -e "No updates available. You are running the latest version (v${VERSION})."
        return 0
    fi

    echo -e "Update available: v$VERSION → v$remote_version"

    local script_name target
    script_name=$(basename "${BASH_SOURCE[0]}")
    target="${SCRIPT_DIR}/${script_name}"

    echo -n "Do you want to proceed with the update? [y/N] "
    read -r response
    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        echo "Update cancelled."
        return 0
    fi

    # Download next to the script first and only replace it once the download
    # is complete and looks like a real CLIX script. Otherwise an error page
    # or a cut-off download could overwrite a working CLIX.
    local new_file
    new_file=$(mktemp "${SCRIPT_DIR}/.clix_update.XXXXXX") || {
        echo "Update failed: could not write to ${SCRIPT_DIR}"
        return 1
    }

    if ! curl -fsSL -o "$new_file" https://raw.githubusercontent.com/jeremehancock/CLIX/main/clix.sh ||
        [[ "$(head -n 1 "$new_file")" != "#!/bin/bash" ]] ||
        ! grep -q "^VERSION=\"${remote_version}\"$" "$new_file" ||
        ! bash -n "$new_file" 2>/dev/null; then
        rm -f "$new_file"
        echo "Update failed: the download was incomplete or not a CLIX script. Nothing was changed."
        return 1
    fi

    # Carry over a token or URL typed into the old script, if there was one.
    local old_plex_url old_plex_token
    old_plex_url=$(grep "^PLEX_URL=" "$target" | cut -d'"' -f2)
    old_plex_token=$(grep "^PLEX_TOKEN=" "$target" | cut -d'"' -f2)
    [[ -n "$old_plex_url" ]] && set_script_value PLEX_URL "$old_plex_url" "$new_file"
    [[ -n "$old_plex_token" ]] && set_script_value PLEX_TOKEN "$old_plex_token" "$new_file"

    # Keep the old file's permissions (mktemp makes it private to the user).
    chmod --reference="$target" "$new_file" 2>/dev/null || chmod 755 "$new_file"
    mv "$new_file" "$target"
    clear_cache

    echo -e "Successfully updated script"
    exit 0
}

# Set NAME="value" on its line in a script file. Done in bash rather than sed
# so characters like | & \ in the value cannot break the edit.
#
# The new text goes into a fresh file that then replaces the old one. Bash
# reads a script bit by bit while running it, so editing the running clix.sh
# in place could confuse it; replacing the file leaves the running copy alone.
set_script_value() {
    local name="$1" value="$2" file="$3" line out="" tmp
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" == "${name}="* ]]; then
            line="${name}=\"${value}\""
        fi
        out+="${line}"$'\n'
    done < "$file"

    tmp=$(mktemp "${file}.XXXXXX") || return 1
    printf '%s' "$out" > "$tmp"
    chmod --reference="$file" "$tmp" 2>/dev/null
    mv "$tmp" "$file"
}

display_help() {
    # Disable terminal echoing to prevent screen clearing
    stty -echo

    # Clear the screen and display help
    clear
    show_help | less -R

    # Re-enable terminal echoing
    stty echo

    # Clear screen after help
    clear
}

# The show_help function remains the same as it was originally in the script
show_help() {
    cat << EOF
CLIX v${VERSION} - Guide

OPTIONS:
    -h          Show this help message
    -v          Show version information
    -u          Update to the latest version
    -l          Sign in with Plex (again, or switch from a typed-in token)
    -s          Switch to a different Plex server
    -o          Sign out of Plex

NAVIGATION:
    ↑/↓         Move up/down in menus
    Enter       Select current item
    ESC         Go back to previous menu, or quit from the main menu
    Ctrl+C      Quit CLIX from any menu, or stop what is playing
    Type to search   Fuzzy finding in any menu

MENU STRUCTURE:
    1. Main Menu
        - Continue Watching
        - Movies
        - TV Shows
        - Music
        - Downloads
        - Switch Server (when signed in with Plex)
        - Sign Out (when signed in with Plex)
        - Update
        - Help
        - Quit

        If your server can't be reached, there is a shorter menu
        with Downloads, Try Again, Help and Quit

    2. Library Selection
        → Select your preferred library

        If there is only one library of the selected
        library type it will be auto selected

    3. Media Selection
        Movies: Select movie from list
        TV Shows: Select show → season → episode
                  (the show's next episode is listed above its seasons)
        Music: Select artist → album → track

RESUMING:
    Continue Watching lists half-watched movies and episodes, and the
    next episode of shows you are following, from all your libraries.

    Anything with a saved position offers "Resume from ...", wherever
    you open it, next to "Play from Plex (from the beginning)". If you
    have downloaded it, "Resume Local File from ..." plays your copy
    instead. Your position is saved to Plex either way.

    The Downloads menu offers the same for your downloaded files. A file
    downloaded before CLIX 1.7.0 starts from the beginning there until you
    open its title once from Movies, TV Shows or Continue Watching.

    Music only has saved positions in libraries with "Store track
    progress" turned on in Plex, such as audiobooks.

WATCHING OFFLINE:
    Download what you want to watch before you go. If CLIX can't reach
    your server it still opens, and your files play from Downloads.

    CLIX keeps your position in movies and episodes on this computer, so
    you can stop and resume while offline. The next time it connects to
    your server, it sends the position to Plex. If you watched to the
    end, the title is marked as watched.

    The most recent viewing wins. If you watched the same title in
    another Plex app after you watched it offline, Plex keeps the
    position from that app and CLIX drops its own.

    Songs and audiobooks don't keep a position while offline.

SIGNING IN:
    The first time you run CLIX it opens your browser so you can sign
    in with Plex. With no desktop (for example over SSH) it shows a
    short code to enter at https://plex.tv/link instead.
    Your sign-in is saved in ${CONFIG_FILE}

DEPENDENCIES:
    Required: curl, xmlstarlet, fzf, mpv, md5sum

Press q to return to main menu

EOF
}

check_dependencies() {
    local deps=("curl" "xmlstarlet" "fzf" "mpv" "md5sum")
    local missing=()

    for dep in "${deps[@]}"; do
        if ! command -v "$dep" >/dev/null 2>&1; then
            missing+=("$dep")
        fi
    done

    if [ ${#missing[@]} -ne 0 ]; then
        echo "Missing required dependencies: ${missing[*]}"
        echo "Please install them and try again."
        exit 1
    fi
}

# Try the current server address and token.
# Returns 0 if they work, 1 if the server cannot be reached, 2 if the token is refused.
# Only a clear "no" from the server counts as refused. Anything else that isn't
# a proper answer, such as a hotel's Wi-Fi login page, counts as not reached.
test_plex_connection() {
    if [[ -z "$PLEX_URL" ]] || [[ -z "$PLEX_TOKEN" ]]; then
        return 2
    fi

    local server_id
    server_id=$(curl -s -m 10 "${PLEX_URL}/identity" | xml_value "/MediaContainer/@machineIdentifier")
    [[ -z "$server_id" ]] && return 1
    if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
        PLEX_SERVER_ID="$server_id"
    elif [[ "$server_id" != "$PLEX_SERVER_ID" ]]; then
        # A different Plex server is at this address, so don't send it our token.
        return 1
    fi

    local auth_response auth_code
    auth_response=$(curl -s -m 10 -w '\n%{http_code}' -H @"$(plex_headers)" "${PLEX_URL}/library/sections")
    auth_code="${auth_response##*$'\n'}"
    auth_response="${auth_response%$'\n'*}"

    [[ "$auth_code" == "401" || "$auth_code" == "403" ]] && return 2
    [[ "$(xml_value "count(/MediaContainer)" <<< "$auth_response")" == "1" ]] || return 1

    local server_info
    server_info=$(curl -s -m 10 -H @"$(plex_headers)" "${PLEX_URL}/")

    local server_name
    server_name=$(echo "$server_info" | xmlstarlet sel -t -v "/MediaContainer/@friendlyName" 2>/dev/null)

    if [[ -z "$server_name" ]]; then
        server_name=$(echo "$server_info" | xmlstarlet sel -t -v "/MediaContainer/@title" 2>/dev/null || echo "Unknown")
    fi

    local library_count
    library_count=$(echo "$auth_response" | xmlstarlet sel -t -v "count(/MediaContainer/Directory)")

    echo "Successfully connected to Plex server: $server_name"
    echo "Found $library_count available libraries"
    return 0
}

# Connect to the server, fixing what we can. If it can't be reached, OFFLINE is
# set and CLIX carries on with only the downloads.
check_plex_credentials() {
    OFFLINE=false
    echo "Checking Plex server connection..."

    local rc
    test_plex_connection
    rc=$?

    # With Sign in with Plex we can often fix problems ourselves: look up a
    # new address if the server moved, or sign in again if the token stopped
    # working (for example after removing CLIX from Authorized Devices).
    if (( rc != 0 )) && [[ "$CREDENTIAL_SOURCE" == "config" ]]; then
        if (( rc == 1 )); then
            echo "Could not reach ${PLEX_SERVER_NAME:-your Plex server} at its saved address. Looking for a new one..."
            choose_server "$PLEX_SERVER_ID"
            case $? in
                0) test_plex_connection; rc=$? ;;
                2) rc=2 ;;
            esac
        fi

        if (( rc == 2 )); then
            echo "Your Plex sign-in is no longer valid. Please sign in again."
            sleep 2
            if plex_sign_in; then
                test_plex_connection
                rc=$?
            fi
        fi
    fi

    case $rc in
        0)
            sleep 2
            ;;
        1)
            OFFLINE=true
            echo
            echo "Could not connect to Plex server at ${PLEX_URL}"
            echo "Please check if:"
            echo "1. The Plex server is running"
            echo "2. Your network connection is working"
            if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
                echo "3. The PLEX_URL at the top of clix.sh is correct"
            else
                echo "3. You picked the right server (run ./clix.sh -s to choose another)"
            fi
            echo
            echo "You can still watch your downloads."
            sleep 3
            ;;
        *)
            echo "Error: Invalid Plex token or unauthorized access"
            if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
                echo "The server is reachable, but the token in clix.sh does not have access to it"
                echo "Please check your Plex token, or clear it to use Sign in with Plex"
            else
                echo "Run ./clix.sh -l to sign in again"
            fi
            exit 1
            ;;
    esac
}

# Every menu goes through here, so ESC and Ctrl+C work the same everywhere.
# ESC prints nothing, which callers treat as "go back". Ctrl+C quits CLIX.
#
# fzf gives both keys the same exit code, so --expect makes it print the key
# on a first line of its own, which is blank for Enter. Menus run in a subshell
# (a child copy of this script) where "exit" would only end the copy, so Ctrl+C
# signals the main script instead. main sets what happens on that signal.
fzf_menu() {
    local output status
    output=$(fzf --expect=ctrl-c "$@")
    status=$?

    if [[ "${output%%$'\n'*}" == "ctrl-c" ]]; then
        kill -USR1 $$
        return 130
    fi

    [[ "$output" == *$'\n'* ]] && printf '%s\n' "${output#*$'\n'}"
    return "$status"
}

####################
# Download records #
####################

# Where CLIX keeps what it knows about a downloaded file. "link" says which
# Plex title it is. "position" says how far in this account is, and whether
# Plex knows that yet. The name is a fingerprint of the file's place in the
# downloads folder, so odd characters in titles don't matter.
# Usage: record_path <downloaded file> <link|position>
record_path() {
    local file="${1#"${DOWNLOAD_BASE_DIR}"/}" id
    id=$(printf '%s' "$file" | tr -s '/' | md5sum | cut -d' ' -f1)
    if [[ "$2" == "position" ]]; then
        printf '%s/%s.%s.position' "$RECORDS_DIR" "$id" "${PLEX_ACCOUNT_ID:-unknown}"
    else
        printf '%s/%s.link' "$RECORDS_DIR" "$id"
    fi
}

# Print KEY="value" lines. Line breaks are removed, as in save_config.
# Usage: record_lines <KEY> <value> [<KEY> <value>...]
record_lines() {
    while (( $# >= 2 )); do
        printf '%s="%s"\n' "$1" "${2//[$'\n\r']/}"
        shift 2
    done
}

# Save stdin as a record. It is written beside the old one and then swapped in,
# so a power cut can't leave half a file.
save_record() {
    local record="$1" tmp
    mkdir -p "$RECORDS_DIR" && tmp=$(mktemp "${RECORDS_DIR}/tmp.XXXXXX") || return 1
    cat > "$tmp" && mv "$tmp" "$record"
}

# Get a title's details from Plex, never from the cache.
# Returns 1 if the server didn't answer, 2 if it has no such title.
get_title_details() {
    local status
    curl -sf -m 5 -H @"$(plex_headers)" "${PLEX_URL}/library/metadata/${1}"
    status=$?
    (( status == 0 )) && return 0
    (( status == 22 )) && return 2
    return 1
}

# Read one detail of a title from Plex's reply (stdin).
title_value() {
    xml_value "(//Video | //Track)[1]/@${1}"
}

# Remember which Plex title a downloaded file is. The ID alone is not enough: a
# rebuilt server can give it to another title, which the guid would show.
# Usage: link_download <file> <type> <ID> <Plex's reply about the title>
link_download() {
    local file="$1" type="$2" key="$3" guid
    guid=$(title_value guid <<< "$4")
    [[ "$key" =~ ^[0-9]+$ && -n "$guid" && -n "$PLEX_SERVER_ID" ]] || return 1

    record_lines FILE "${file#"${DOWNLOAD_BASE_DIR}"/}" TYPE "$type" \
        SERVER "$PLEX_SERVER_ID" KEY "$key" GUID "$guid" |
        save_record "$(record_path "$file" link)"
}

# Link a file that was downloaded before CLIX did this, now that its title has
# been opened. A link that still works is left alone, for example when the same
# movie is also in another library or on another server.
link_old_download() {
    local file="$1" type="$2" key="$3" reply="$4"
    local link old_key details
    link=$(record_path "$file" link)

    if [[ -f "$link" ]]; then
        [[ "$(file_get "$link" SERVER)" == "$PLEX_SERVER_ID" ]] || return 0
        old_key=$(file_get "$link" KEY)
        if [[ "$old_key" == "$key" ]]; then
            details="$reply"
        else
            details=$(get_title_details "$old_key")
            (( $? == 1 )) && return 0
        fi
        [[ "$(title_value guid <<< "$details")" == "$(file_get "$link" GUID)" ]] && return 0
    fi
    link_download "$file" "$type" "$key" "$reply"
}

# Is this position (in milliseconds) close enough to the end to count as
# watched? Plex uses 90% unless the server's owner changed it.
is_near_end() {
    [[ "$1" =~ ^[0-9]{1,12}$ && "$2" =~ ^[0-9]{1,12}$ ]] || return 1
    (( 10#$2 > 0 && 10#$1 * 100 >= 10#$2 * 90 ))
}

# Keep the position Plex has for a linked movie or episode, so it can still be
# resumed if the server can't be reached next time.
# Usage: keep_plex_position <file> <ID> <Plex's reply about the title>
keep_plex_position() {
    local file="$1" key="$2" reply="$3"
    local link record type offset
    link=$(record_path "$file" link)
    record=$(record_path "$file" position)
    type=$(file_get "$link" TYPE)
    [[ "$type" == "movie" || "$type" == "episode" ]] || return 0
    [[ "$(file_get "$link" SERVER)" == "$PLEX_SERVER_ID" && "$(file_get "$link" KEY)" == "$key" ]] || return 0
    # One that Plex hasn't been told about yet is newer.
    [[ "$(file_get "$record" SENT)" == "0" ]] && return 0

    offset=$(title_value viewOffset <<< "$reply")
    if ! format_time "$offset" > /dev/null; then
        rm -f "$record"
        return 0
    fi
    {
        position_info "$file"
        record_lines POSITION "$offset" LENGTH "$(title_value duration <<< "$reply")" \
            TIME "$(date +%s)" WATCHED 0 SENT 1
    } | save_record "$record"
}

# The part of a position record that says which title it belongs to.
position_info() {
    local link
    link=$(record_path "$1" link)
    record_lines FILE "$(file_get "$link" FILE)" SERVER "$(file_get "$link" SERVER)" \
        KEY "$(file_get "$link" KEY)" GUID "$(file_get "$link" GUID)"
}

# The position CLIX kept for a file, or nothing if there is none to resume.
kept_position() {
    local record position
    record=$(record_path "$1" position)
    position=$(file_get "$record" POSITION)
    is_near_end "$position" "$(file_get "$record" LENGTH)" && return 0
    printf '%s' "$position"
}

# Tell Plex about everything watched while it couldn't be reached. Only
# positions for this server and account are sent. Anything that fails is kept
# for next time.
send_kept_positions() {
    [[ "$OFFLINE" == false && -n "$PLEX_ACCOUNT_ID" && -n "$PLEX_SERVER_ID" ]] || return 0
    local record
    for record in "$RECORDS_DIR"/*."$PLEX_ACCOUNT_ID".position; do
        [[ "$(file_get "$record" SENT)" == "0" ]] || continue
        [[ "$(file_get "$record" SERVER)" == "$PLEX_SERVER_ID" ]] || continue
        # If the server stopped answering, don't wait again for every file.
        send_kept_position "$record" || return 0
    done
}

# Returns 1 only if the server didn't answer.
send_kept_position() {
    local record="$1"
    local key position length watched_at now reply status last_viewed
    key=$(file_get "$record" KEY)
    position=$(file_get "$record" POSITION)
    length=$(file_get "$record" LENGTH)
    watched_at=$(file_get "$record" TIME)
    [[ "$key" =~ ^[0-9]+$ && "$position" =~ ^[0-9]{1,12}$ && "$watched_at" =~ ^[0-9]{1,12}$ ]] || return 0

    reply=$(get_title_details "$key")
    status=$?
    (( status == 1 )) && return 1
    # The title is gone, or the ID now belongs to another one.
    (( status == 0 )) && [[ "$(title_value guid <<< "$reply")" == "$(file_get "$record" GUID)" ]] || return 0

    # The most recent viewing wins. If the title was watched somewhere else
    # after this, Plex is right and our position is old.
    last_viewed=$(title_value lastViewedAt <<< "$reply")
    [[ -z "$last_viewed" || "$last_viewed" =~ ^[0-9]{1,12}$ ]] || return 0
    now=$(date +%s)
    (( 10#$watched_at > now )) && watched_at=$now
    if (( 10#${last_viewed:-0} > 10#$watched_at )); then
        rm -f "$record"
        return 0
    fi

    # These save straight to the title. A normal playback report would show up
    # in Now Playing and Tautulli as a stream that isn't happening.
    local title="key=${key}&identifier=com.plexapp.plugins.library"
    if [[ "$(file_get "$record" WATCHED)" == "1" ]]; then
        curl -sf -m 5 -o /dev/null -H @"$(plex_headers)" "${PLEX_URL}/:/scrobble?${title}" || return 1
    fi
    if is_near_end "$position" "$length"; then
        rm -f "$record"
        return 0
    fi
    curl -sf -m 5 -o /dev/null -H @"$(plex_headers)" \
        "${PLEX_URL}/:/progress?${title}&time=$((10#$position))&state=stopped" || return 1

    {
        grep -vE '^(WATCHED|SENT)=' "$record"
        record_lines WATCHED 0 SENT 1
    } | save_record "$record"
}

# Forget files that are no longer there. A position Plex hasn't been told about
# stays until it has been sent.
remove_old_records() {
    local record
    rm -f "$RECORDS_DIR"/tmp.* "$RECORDS_DIR"/*.new
    for record in "$RECORDS_DIR"/*.link "$RECORDS_DIR"/*.position; do
        [[ -f "$record" ]] || continue
        [[ -f "${DOWNLOAD_BASE_DIR}/$(file_get "$record" FILE)" ]] && continue
        [[ "$(file_get "$record" SENT)" == "0" ]] && continue
        rm -f "$record"
    done
}

# Play a file picked in the Downloads menu, offering to resume it if it has a
# saved position.
# Usage: play_download <file> <title>
play_download() {
    local file="$1" title="$2"
    local link key
    link=$(record_path "$file" link)
    key=$(file_get "$link" KEY)

    # Without a link there is no telling which title this is, so just play it.
    if [[ ! "$key" =~ ^[0-9]+$ ]]; then
        mpv --title="$title" "$file"
        return
    fi

    # Use Plex's position if this is the server the file came from and it still
    # has the title. Otherwise use our own, and don't report to this server.
    local position reporting="no-report" reply
    position=$(kept_position "$file")
    if [[ "$OFFLINE" == false && "$(file_get "$link" SERVER)" == "$PLEX_SERVER_ID" ]]; then
        send_kept_positions
        if reply=$(get_title_details "$key") &&
           [[ "$(title_value guid <<< "$reply")" == "$(file_get "$link" GUID)" ]]; then
            reporting=""
            keep_plex_position "$file" "$key" "$reply"
            # If ours couldn't be sent just now, it is still the newest.
            if [[ "$(file_get "$(record_path "$file" position)" SENT)" != "0" ]]; then
                position=$(title_value viewOffset <<< "$reply")
            fi
        fi
    fi

    local start_seconds=0 resume_time action
    if resume_time=$(format_time "$position"); then
        action=$(printf '%s\n' "Resume Local File from ${resume_time}" \
            "Play Local File (from the beginning)" "Cancel" |
            fzf_menu --reverse --header="Select Action for: $title" --prompt="Choose action > ")
        case "$action" in
            "Resume Local File from "*) start_seconds=$((10#$position / 1000)) ;;
            "Play Local File"*) ;;
            *) return 0 ;;
        esac
    fi

    clear
    play_media "$key" "$(file_get "$link" TYPE)" "$title" "$start_seconds" "$file" "$reporting"
}

downloads_menu() {
    while true; do
        local choice
        choice=$(echo -e "Movies\nTV Shows\nMusic" | fzf_menu --reverse --header="Downloads Menu" --prompt="Search Downloads > ")

        case "$choice" in
            Movies) list_downloaded_movies ;;
            "TV Shows") list_downloaded_shows ;;
            Music) list_downloaded_music ;;
            "") break ;;
        esac
    done
}

list_downloaded_movies() {
    if [ ! -d "$MOVIES_DIR" ] || [ -z "$(ls -A "$MOVIES_DIR")" ]; then
        echo -e "< Go back" | fzf_menu --reverse --header="No downloaded movies found" --disabled
        clear
        return
    fi

    while true; do
        local movies
        movies=$(find "$MOVIES_DIR" -type f -exec basename {} \; | sort -k2,2)

        local display_movies=""
        declare -A filename_map

        while IFS= read -r movie; do
            local display_name="${movie%.*}"
            # Convert asterisks back to slashes for display
            display_name=$(echo "$display_name" | tr '*' '/')
            display_movies+="$display_name"$'\n'
            filename_map["$display_name"]="$movie"
        done <<< "$movies"

        local chosen_display
        chosen_display=$(echo -e "$display_movies" | sed '/^$/d' | fzf_menu --reverse --header="Select Downloaded Movie" --prompt="Search Downloaded Movies > ")

        if [[ -z "$chosen_display" ]]; then
            break
        fi

        local movie_file="${filename_map[$chosen_display]}"

        play_download "${MOVIES_DIR}/${movie_file}" "$chosen_display"
        clear
    done
}

list_downloaded_shows() {
    if [ ! -d "$SHOWS_DIR" ] || [ -z "$(ls -A "$SHOWS_DIR")" ]; then
        echo -e "< Go back" | fzf_menu --reverse --header="No downloaded TV shows found" --disabled
        clear
        return
    fi

    while true; do
        local shows
        shows=$(find "$SHOWS_DIR" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort -k2,2)

        # Convert asterisks to slashes for display
        local display_shows=""
        declare -A show_map

        while IFS= read -r show; do
            local display_name="${show//\*//}"
            display_shows+="$display_name"$'\n'
            show_map["$display_name"]="$show"
        done <<< "$shows"

        local chosen_show_display
        chosen_show_display=$(echo -e "$display_shows" | sed '/^$/d' | fzf_menu --reverse --header="Select Downloaded TV Show" --prompt="Search Downloaded TV Shows > ")

        if [[ -z "$chosen_show_display" ]]; then
            break
        fi

        local original_show="${show_map[$chosen_show_display]}"

        while true; do
            local seasons
            seasons=$(find "$SHOWS_DIR/$original_show" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort -V)

            if [[ -z "$seasons" ]]; then
                echo -e "< Go back" | fzf_menu --reverse --header="No seasons found" --disabled
                clear
                break
            fi

            local display_seasons=""
            declare -A season_map
            while IFS= read -r season; do
                local display_name="${season//\*//}"
                display_seasons+="$display_name"$'\n'
                season_map["$display_name"]="$season"
            done <<< "$seasons"

            local chosen_season_display
            chosen_season_display=$(echo -e "$display_seasons" | sed '/^$/d' | fzf_menu --reverse --header="TV Show: $chosen_show_display
Select Downloaded Season" --prompt="Search Downloaded Seasons > ")

            if [[ -z "$chosen_season_display" ]]; then
                break
            fi

            local original_season="${season_map[$chosen_season_display]}"

            while true; do
                local episodes
                episodes=$(find "$SHOWS_DIR/$original_show/$original_season" -type f -exec basename {} \; | sort -V)

                if [[ -z "$episodes" ]]; then
                    echo -e "< Go back" | fzf_menu --reverse --header="No episodes found" --disabled
                    clear
                    break
                fi

                local display_episodes=""
                declare -A filename_map

                while IFS= read -r episode; do
                    local base_name="${episode%.*}"
                    # Extract episode number and title
                    if [[ $base_name =~ S[0-9]+E([0-9]+)[[:space:]]-[[:space:]](.+)$ ]]; then
                        local ep_num="${BASH_REMATCH[1]}"
                        local ep_title="${BASH_REMATCH[2]}"
                        # Remove leading zeros from episode number
                        ep_num=$((10#$ep_num))
                        # Create simple display format
                        local display_name="${ep_num}. ${ep_title}"
                        display_episodes+="$display_name"$'\n'
                        filename_map["$display_name"]="$episode"
                    else
                        # Fallback to full name if pattern doesn't match
                        local display_name="${base_name//\*//}"
                        display_episodes+="$display_name"$'\n'
                        filename_map["$display_name"]="$episode"
                    fi
                done <<< "$episodes"

                local chosen_display
                chosen_display=$(echo -e "$display_episodes" | sed '/^$/d' | fzf_menu --reverse --header="TV Show: $chosen_show_display
Season: $chosen_season_display
Select Downloaded Episode" --prompt="Search Downloaded Episodes > ")

                if [[ -z "$chosen_display" ]]; then
                    break
                fi

                local episode_file="${filename_map[$chosen_display]}"
                # Extract episode number and title from filename
                if [[ $episode_file =~ S([0-9]{2})E([0-9]{2})[[:space:]]-[[:space:]](.+)\..+ ]]; then
                    local season_num="${BASH_REMATCH[1]}"
                    local episode_num="${BASH_REMATCH[2]}"
                    local episode_title="${BASH_REMATCH[3]}"
                    local display_title="${chosen_show_display} - S${season_num}E${episode_num} - ${episode_title}"
                    play_download "${SHOWS_DIR}/${original_show}/${original_season}/${episode_file}" "$display_title"
                else
                    play_download "${SHOWS_DIR}/${original_show}/${original_season}/${episode_file}" "$chosen_show_display - $chosen_season_display - $chosen_display"
                fi
                clear
            done
        done
    done
}

list_downloaded_music() {
    if [ ! -d "$MUSIC_DIR" ] || [ -z "$(ls -A "$MUSIC_DIR")" ]; then
        echo -e "< Go back" | fzf_menu --reverse --header="No downloaded music found" --disabled
        clear
        return
    fi

    while true; do
        local artists
        artists=$(find "$MUSIC_DIR" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort)

        local display_artists=""
        declare -A artist_map
        while IFS= read -r artist; do
            # Convert asterisks to slashes for display
            local display_name="${artist//\*//}"
            display_artists+="$display_name"$'\n'
            artist_map["$display_name"]="$artist"
        done <<< "$artists"

        local chosen_artist_display
        chosen_artist_display=$(echo -e "$display_artists" | sed '/^$/d' | fzf_menu --reverse --header="Select Downloaded Artist" --prompt="Search Downloaded Artists > ")

        if [[ -z "$chosen_artist_display" ]]; then
            break
        fi

        local original_artist="${artist_map[$chosen_artist_display]}"

        while true; do
            local albums
            albums=$(find "$MUSIC_DIR/$original_artist" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort)

            if [[ -z "$albums" ]]; then
                echo -e "< Go back" | fzf_menu --reverse --header="No albums found" --disabled
                clear
                break
            fi

            local display_albums=""
            declare -A album_map
            while IFS= read -r album; do
                # Convert asterisks to slashes for display
                local display_name="${album//\*//}"
                display_albums+="$display_name"$'\n'
                album_map["$display_name"]="$album"
            done <<< "$albums"

            local chosen_album_display
            chosen_album_display=$(echo -e "$display_albums" | sed '/^$/d' | fzf_menu --reverse --header="Artist: $chosen_artist_display
Select Downloaded Album" --prompt="Search Downloaded Albums > ")

            if [[ -z "$chosen_album_display" ]]; then
                break
            fi

            local original_album="${album_map[$chosen_album_display]}"

            while true; do
                local tracks
                tracks=$(find "$MUSIC_DIR/$original_artist/$original_album" -type f -exec basename {} \; | sort -V)

                if [[ -z "$tracks" ]]; then
                    echo -e "< Go back" | fzf_menu --reverse --header="No tracks found" --disabled
                    clear
                    break
                fi

                local display_tracks=""
                declare -A track_map
                while IFS= read -r track; do
                    local base_name="${track%.*}"
                    # Extract track number and title
                    if [[ $base_name =~ -[[:space:]]([0-9]+)[[:space:]]-[[:space:]](.+)$ ]]; then
                        local track_num="${BASH_REMATCH[1]}"
                        local track_title="${BASH_REMATCH[2]}"
                        # Remove leading zeros from track number
                        track_num=$((10#$track_num))
                        # Create simple display format
                        local display_name="${track_num}. ${track_title}"
                        display_tracks+="$display_name"$'\n'
                        track_map["$display_name"]="$track"
                    else
                        # Fallback to full name if pattern doesn't match
                        local display_name="${base_name//\*//}"
                        display_tracks+="$display_name"$'\n'
                        track_map["$display_name"]="$track"
                    fi
                done <<< "$tracks"

                local chosen_track_display
                chosen_track_display=$(echo -e "$display_tracks" | sed '/^$/d' | fzf_menu --reverse --header="Artist: $chosen_artist_display
Album: $chosen_album_display
Select Downloaded Track" --prompt="Search Downloaded Tracks > ")

                if [[ -z "$chosen_track_display" ]]; then
                    break
                fi

                local track_file="${track_map[$chosen_track_display]}"
                play_download "${MUSIC_DIR}/${original_artist}/${original_album}/${track_file}" "$chosen_artist_display - $chosen_album_display - $chosen_track_display"
                clear
            done
        done
    done
}

# Fetch a Plex endpoint and emit the parsed, entity-decoded result, caching it
# on disk. Usage: cached_plex_query <cache_key> <url> <xmlstarlet args...>
cached_plex_query() {
    local cache_key="$1" url="$2"
    shift 2

    local cached_data
    if cached_data=$(cache_get "$cache_key"); then
        printf '%s\n' "$cached_data"
        return 0
    fi

    local response
    response=$(curl -s -H @"$(plex_headers)" "$url")

    if [[ -z "$response" ]]; then
        echo "Error: No response from Plex server." >&2
        return 1
    fi

    echo "$response" | xmlstarlet "$@" | sed 's/&amp;/\&/g' | tee >(cache_set "$cache_key")
}

get_libraries() {
    cached_plex_query "$(get_cache_key "get_libraries")" \
        "${PLEX_URL}/library/sections" \
        sel -t -m "//Directory" -v "concat(@key, '|', @title, '|', @type)" -n
}

get_library_contents() {
    local library_key="$1"
    local cache_key
    cache_key=$(get_cache_key "get_library_contents" "$library_key")
    local cached_data

    if cached_data=$(cache_get "$cache_key"); then
        echo "$cached_data"
        return
    fi    # Changed from } to fi

    local page=1
    local page_size=50
    local all_items=""

    local libraries
    libraries=$(get_libraries | grep "|${library_key}|")
    local library_name
    library_name=$(echo "$libraries" | cut -d'|' -f2)

    local total_size
    local first_response
    first_response=$(curl -s -H @"$(plex_headers)" "${PLEX_URL}/library/sections/${library_key}/all?X-Plex-Container-Start=0&X-Plex-Container-Size=1")
    total_size=$(echo "$first_response" | xmlstarlet sel -t -v "/MediaContainer/@totalSize" -n)

    if [[ "$total_size" -eq 0 ]]; then
        echo "EMPTY_LIBRARY"
        return 0
    fi

    local first_item_type
    first_item_type=$(echo "$first_response" | xmlstarlet sel -t -m "//Video | //Directory" -v "name()" -n | head -n 1)
    if [[ -z "$first_item_type" ]]; then
        echo "EMPTY_LIBRARY"
        return 0
    fi

    echo "Retrieving contents of library: $library_name" >&2
    echo "Total items: $total_size" >&2
    clear >&2

    while true; do
        local start_index=$(((page - 1) * page_size))
        local response
        response=$(curl -s -H @"$(plex_headers)" "${PLEX_URL}/library/sections/${library_key}/all?X-Plex-Container-Start=${start_index}&X-Plex-Container-Size=${page_size}")
        if [[ -z "$response" ]]; then
            echo "EMPTY_LIBRARY"
            return 0
        fi
        local current_items
        if [[ "$first_item_type" == "Video" ]]; then
            current_items=$(echo "$response" | xmlstarlet sel -t -m "//Video" -v "concat(@title, ' (', @year, ')|', @ratingKey)" -n | sed 's/&amp;/\&/g')
        elif [[ "$first_item_type" == "Directory" ]]; then
            # Shows get their year, so two with the same name can be told apart.
            # Skip it when the title already has it. Artists have no year.
            current_items=$(echo "$response" | xmlstarlet sel -t -m "//Directory" \
                -v "@title" \
                --if "@year and not(contains(@title, concat('(', @year, ')')))" -v "concat(' (', @year, ')')" -b \
                -v "concat('|', @ratingKey)" -n | sed 's/&amp;/\&/g')
        else
            echo "EMPTY_LIBRARY"
            return 0
        fi

        if [[ -z "$current_items" ]]; then
            break
        fi

        all_items+="$current_items"$'\n'
        local current_count=$((page * page_size))
        if [[ $current_count -gt "$total_size" ]]; then
            current_count="$total_size"
        fi

        local progress_percent=$((current_count * 100 / total_size))

        printf "\rRetrieving items: [%-50s] %d%% (%d/%d)" \
            "$(printf "#%.0s" $(seq 1 $((progress_percent / 2))))" \
            "$progress_percent" "$current_count" "$total_size" >&2

        if [[ $((page * page_size)) -ge "$total_size" ]]; then
            break
        fi
        ((page++))
    done
    echo "" >&2
    clear >&2

    echo "$all_items" | sed '/^$/d' | tee >(cache_set "$cache_key")
}

get_stream_url() {
    local media_key="$1"
    local media_type="$2"

    local response
    response=$(curl -s -H @"$(plex_headers)" "${PLEX_URL}/library/metadata/${media_key}")

    if [[ -z "$response" ]]; then
        echo "Error: No response from Plex server." >&2
        return 1
    fi

    local stream_url
    stream_url=$(echo "$response" | xmlstarlet sel -t -m "//Part" -v "@key" -n)

    if [[ -z "$stream_url" ]]; then
        echo "Error: Could not retrieve stream URL." >&2
        return 1
    fi

    # Return the URL without the token; callers send the token from a
    # private header file so it never appears in the process list.
    echo "${PLEX_URL}${stream_url}"
}

get_albums() {
    local artist_key="$1"
    cached_plex_query "$(get_cache_key "get_albums" "$artist_key")" \
        "${PLEX_URL}/library/metadata/${artist_key}/children" \
        sel -t -m "//Directory" -v "concat(@title, '|', @ratingKey)" -n
}

get_tracks() {
    local album_key="$1"
    cached_plex_query "$(get_cache_key "get_tracks" "$album_key")" \
        "${PLEX_URL}/library/metadata/${album_key}/children" \
        sel -t -m "//Track" -v "concat(@index, '. ', @title, '|', @ratingKey)" -n
}

get_seasons() {
    local show_key="$1"
    local cache_key
    cache_key=$(get_cache_key "get_seasons" "$show_key")
    local cached_data

    if cached_data=$(cache_get "$cache_key"); then
        echo "$cached_data"
        return
    fi

    local response
    response=$(curl -s -H @"$(plex_headers)" "${PLEX_URL}/library/metadata/${show_key}/children")

    if [[ -z "$response" ]]; then
        echo "Error: No response from Plex server." >&2
        return 1
    fi

    echo "$response" | xmlstarlet sel -t -m "//Directory[@type='season']" -v "@title" -o "|" -v "@ratingKey" -n | \
    grep -v "^All episodes|" | sort -V | sed 's/&amp;/\&/g' | tee >(cache_set "$cache_key")
}

get_episodes() {
    local season_key="$1"
    cached_plex_query "$(get_cache_key "get_episodes" "$season_key")" \
        "${PLEX_URL}/library/metadata/${season_key}/children" \
        sel -t -m "//Video" -v "concat(@index, '. ', @title, '|', @ratingKey)" -n
}

# Turn a position in milliseconds into 42:10 or 1:30:00. Prints nothing and
# returns 1 when there is no usable position.
#
# The digits-only check comes first on purpose: Bash can run commands hidden in
# text that is used as a number, and a shared server supplies these values.
format_time() {
    [[ "$1" =~ ^[0-9]{1,12}$ ]] || return 1
    # 10# keeps a leading zero from being read as an octal number.
    local total=$((10#$1 / 1000))
    (( total > 0 )) || return 1

    if (( total >= 3600 )); then
        printf '%d:%02d:%02d' $((total / 3600)) $((total % 3600 / 60)) $((total % 60))
    else
        printf '%d:%02d' $((total / 60)) $((total % 60))
    fi
}

# Describe how far in a title is, for the end of a menu row.
# Usage: progress_label <position> <length>   (both in milliseconds)
progress_label() {
    local position length
    if ! position=$(format_time "$1"); then
        echo "[next up]"
    elif length=$(format_time "$2"); then
        echo "[${position} / ${length}]"
    else
        echo "[${position}]"
    fi
}

# How every list of episodes that isn't inside a season names them, as XPath.
# A missing season or episode number becomes 00.
EPISODE_CODE="concat('S', format-number(concat('0', @parentIndex), '00'), 'E', format-number(concat('0', @index), '00'), ' - ', @title)"

# List half-watched titles and next episodes from every library, as
# "title  [progress]|type:ID" rows. Never cached, so it is right after watching.
# Returns 1 if the server didn't answer.
get_continue_watching() {
    local response status
    response=$(curl -sf -m 15 -H @"$(plex_headers)" \
        "${PLEX_URL}/hubs/continueWatching?X-Plex-Container-Start=0&X-Plex-Container-Size=100")
    status=$?

    # Servers too old for this list answer with an error page, which curl -f
    # reports as 22. Their On Deck list is the closest thing.
    if (( status == 22 )); then
        response=$(curl -sf -m 15 -H @"$(plex_headers)" "${PLEX_URL}/library/onDeck")
        status=$?
    fi
    (( status == 0 )) || return 1

    # The name comes last because it is the only field that can contain a |.
    local type key position length name
    while IFS='|' read -r type key position length name; do
        [[ "$key" =~ ^[0-9]+$ ]] || continue
        printf '%s  %s|%s:%s\n' "$name" "$(progress_label "$position" "$length")" "$type" "$key"
    done < <(echo "$response" | xmlstarlet sel -t \
        -m "//Video[@type='movie' or @type='episode']" \
        -v "concat(@type, '|', @ratingKey, '|', @viewOffset, '|', @duration, '|')" \
        --if "@type='episode'" -v "concat(@grandparentTitle, ' - ', ${EPISODE_CODE})" \
        --else -v "concat(@title, ' (', @year, ')')" -b \
        -n 2>/dev/null | sed 's/&amp;/\&/g')
}

# The next episode of one show as a "title|episode:ID" row, or nothing if Plex
# has none. Never cached, for the same reason as above.
get_next_episode() {
    local show_key="$1"
    local response
    response=$(curl -sf -m 15 -H @"$(plex_headers)" \
        "${PLEX_URL}/library/metadata/${show_key}?includeOnDeck=1") || return 1

    local key position length name
    IFS='|' read -r key position length name < <(echo "$response" | xmlstarlet sel -t \
        -m "(//OnDeck/Video)[1]" \
        -v "concat(@ratingKey, '|', @viewOffset, '|', @duration, '|', ${EPISODE_CODE})" \
        -n 2>/dev/null | sed 's/&amp;/\&/g')
    [[ "$key" =~ ^[0-9]+$ ]] || return 1

    local progress=""
    format_time "$position" > /dev/null && progress="  $(progress_label "$position" "$length")"
    printf 'Next episode: %s%s|episode:%s\n' "$name" "$progress" "$key"
}

# Play a title and report it to Plex.
# Usage: play_media <ID> <type> <title> [start in seconds] [downloaded file] [no-report]
# With a downloaded file, mpv opens that instead of streaming from Plex. With
# "no-report" nothing is sent to the server. CLIX also keeps the position of a
# linked movie or episode itself, in case the server can't be reached.
play_media() {
    local media_key="$1"
    local media_type="$2"
    local title="$3"
    local start_seconds="${4:-0}"
    local local_file="${5:-}"
    local reporting="${6:-}"

    local media_url
    if [[ -n "$local_file" ]]; then
        media_url="$local_file"
    elif ! media_url=$(get_stream_url "$media_key" "$media_type"); then
        echo "Error: Could not retrieve stream URL."
        read -r -p "Press Enter to continue..."
        return 1
    fi

    # These two values go into mpv's settings file below. Plex item numbers are
    # always digits, and a server address never contains quotes, commas or
    # spaces; anything else (for example from a tampered shared server) could
    # sneak extra settings into mpv, so refuse it. A downloaded file needs
    # nothing from the server, so it still plays, just without reporting.
    local can_report=true
    if [[ ! "$media_key" =~ ^[0-9]+$ ]] || [[ "$PLEX_URL" =~ [\",[:space:]] ]]; then
        can_report=false
    fi
    if [[ "$can_report" == false && -z "$local_file" ]]; then
        echo "Error: The server sent an unexpected item ID or address, so CLIX will not play it."
        read -r -p "Press Enter to continue..."
        return 1
    fi

    [[ "$reporting" == "no-report" ]] && can_report=false

    # Songs are left out: Plex only keeps positions for music in some libraries.
    local position_file="" position_info=""
    if [[ -n "$local_file" && "$media_type" != "music" &&
          "$(file_get "$(record_path "$local_file" link)" KEY)" == "$media_key" ]] &&
       mkdir -p "$RECORDS_DIR"; then
        position_file=$(record_path "$local_file" position)
        position_info=$(position_info "$local_file")
        # Don't lose that it was watched to the end earlier, if Plex hasn't
        # been told yet.
        if [[ "$(file_get "$position_file" SENT)" == "0" && "$(file_get "$position_file" WATCHED)" == "1" ]]; then
            position_info+=$'\n''WATCHED="1"'
        fi
    fi

    echo "Playing $media_type: $title"

    # mpv can be set to remember positions itself. Turn that off here, or it
    # would override the choice between resuming and starting over.
    local -a mpv_options=(--title="$title" --no-resume-playback)
    (( start_seconds > 0 )) && mpv_options+=(--start="$start_seconds")

    if [[ "$can_report" == false && -z "$position_file" ]]; then
        mpv "${mpv_options[@]}" "$media_url"
        clear
        return 0
    fi

    # Everything secret goes in a private settings file that mpv loads with
    # --include, so the token stays out of the process list. The file also
    # loads the timeline script that tells Plex what is playing.
    prepare_cache_dir
    local timeline_script="${CACHE_DIR}/clix_timeline.lua"
    local mpv_settings="${CACHE_DIR}/.headers_mpv.conf"
    local timeline_headers="${CACHE_DIR}/.headers_timeline"
    write_timeline_script "$timeline_script"
    [[ "$can_report" == true ]] && plex_headers "$PLEX_TOKEN" timeline > /dev/null
    (
        umask 077
        # Only streaming needs the token to fetch the video.
        [[ -z "$local_file" ]] && printf 'http-header-fields="%s"\n' "$(paste -sd, "$timeline_headers")"
        printf 'script="%s"\n' "$timeline_script"
        if [[ "$can_report" == true ]]; then
            printf 'script-opts="clix-headers=%s,clix-url=%s,clix-key=%s"\n' \
                "$timeline_headers" "$PLEX_URL" "$media_key"
        fi
    ) > "$mpv_settings"

    # Where to keep the position goes in environment variables, because a comma
    # or quote in the folder's name would break mpv's own script options.
    CLIX_POSITION_FILE="$position_file" CLIX_POSITION_INFO="$position_info" \
        mpv --include="$mpv_settings" "${mpv_options[@]}" "$media_url"

    rm -f "$mpv_settings" "$timeline_headers"
    clear
    return 0
}

# Write the small mpv add-on (in Lua, mpv's scripting language) that reports
# playback to Plex. Plex only shows a stream in its dashboard, and Tautulli
# only logs it, when the player sends "timeline" updates: what is playing,
# how far in, and whether it is playing, paused or stopped. These updates
# also save the resume point and mark titles as watched near the end.
# For a linked download it also keeps the position in a file, for when the
# server can't be reached.
write_timeline_script() {
    cat > "$1" << 'LUA'
-- CLIX: tell Plex what mpv is playing so it shows in Now Playing and Tautulli.
local mp = require "mp"
local options = require "mp.options"

local opts = { headers = "", url = "", key = "" }
options.read_options(opts, "clix")
local can_report = opts.url ~= "" and opts.key ~= "" and opts.headers ~= ""
local position_file = os.getenv("CLIX_POSITION_FILE") or ""
local position_info = os.getenv("CLIX_POSITION_INFO") or ""
if not can_report and position_file == "" then
    return
end

local last_pos = nil
local last_duration = 0
local stopped = false
local watched = position_info:find('WATCHED="1"', 1, true) ~= nil

mp.observe_property("time-pos", "number", function(_, value)
    if value then last_pos = value end
end)
mp.observe_property("duration", "number", function(_, value)
    if value then last_duration = value end
end)

-- Keep the position in CLIX's own file. "sent" says whether Plex has it too.
-- The first minute doesn't count, as in Plex, so a quick look at a title won't
-- replace the position you had.
local function keep_position(sent)
    if position_file == "" or last_pos < 60 then return end
    if last_pos >= last_duration * 0.9 then watched = true end

    local temporary = position_file .. ".new"
    local file = io.open(temporary, "w")
    if not file then return end
    local ok = file:write(position_info, "\n", string.format(
        'POSITION="%d"\nLENGTH="%d"\nTIME="%d"\nWATCHED="%d"\nSENT="%d"\n',
        math.floor(last_pos * 1000), math.floor(last_duration * 1000), os.time(),
        watched and 1 or 0, sent and 1 or 0))
    if file:close() and ok then os.rename(temporary, position_file) end
end

local function send(state, wait)
    if stopped then return end
    -- Wait until the file has loaded and mpv knows how long it is and where
    -- it is. This goes for "stopped" too: if the file never loaded, reporting
    -- 0:00 would wipe the position saved in Plex.
    if not last_pos or last_duration == 0 then return end
    if state == "stopped" then stopped = true end
    keep_position(false)
    if not can_report then return end

    local url = string.format(
        "%s/:/timeline?ratingKey=%s&key=%%2Flibrary%%2Fmetadata%%2F%s" ..
        "&state=%s&time=%d&duration=%d&identifier=com.plexapp.plugins.library",
        opts.url, opts.key, opts.key, state,
        math.floor(last_pos * 1000), math.floor(last_duration * 1000))

    -- The token is read from the private header file, not passed here.
    local cmd = {
        name = "subprocess",
        args = { "curl", "-sf", "-m", "5", "-o", "/dev/null", "-H", "@" .. opts.headers, url },
        playback_only = false,
        capture_stdout = true,
    }

    if wait then
        local result = mp.command_native(cmd)
        if result and result.status == 0 then keep_position(true) end
    else
        mp.command_native_async(cmd, function() end)
    end
end

local function current_state()
    if mp.get_property_bool("pause") then return "paused" end
    return "playing"
end

-- Report right away when playback starts, pauses, resumes or seeks...
mp.register_event("playback-restart", function() send(current_state()) end)
mp.observe_property("pause", "bool", function() send(current_state()) end)

-- ...and every 10 seconds in between so Plex knows the stream is still alive.
mp.add_periodic_timer(10, function() send(current_state()) end)

-- Wait for the last update so it is sent before mpv closes.
mp.register_event("end-file", function() send("stopped", true) end)
LUA
}

# Decode &amp; and strip characters that are unsafe in filenames (stdin -> stdout).
# A folder name of "." or ".." (say, a show titled "..") is turned into "_",
# so a download can never be written outside the downloads folder.
sanitize_name() {
    sed 's/&amp;/\&/g' | tr -d '\"' | tr ':' '-' |
        sed -E ':a; s#(^|/)\.{1,2}(/|$)#\1_\2#; ta'
}

download_media() {
    local media_key="$1"
    local media_type="$2"
    local title="$3"

    echo -n "Do you want to proceed with the download? [y/N] "
    read -r response
    clear
    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        echo "Download cancelled."
        read -r -p "Press Enter to continue..."
        return 0
    fi

    local media_url
    if ! media_url=$(get_stream_url "$media_key" "$media_type"); then
        echo "Error: Could not retrieve download URL."
        read -r -p "Press Enter to continue..."
        return 1
    fi

    local original_ext
    original_ext=$(echo "$media_url" | grep -oP '\.[^./?]+(?=(\?|$))' || echo ".mp4")

    local response
    response=$(curl -s -H @"$(plex_headers)" "${PLEX_URL}/library/metadata/${media_key}")

    local display_filename safe_filename relative_path
    case "$media_type" in
        movie)
            local clean_title
            clean_title=$(echo "$title" | sed -E 's/ \([0-9]{4}\)$//')

            local year
            year=$(echo "$response" | xmlstarlet sel -t -v "//Video/@year" 2>/dev/null)

            # Keep original title for display
            if [[ -n "$year" ]]; then
                display_filename="${clean_title} (${year})${original_ext}"
            else
                display_filename="${clean_title}${original_ext}"
            fi

            # Create safe version for filesystem
            safe_filename=$(echo "$display_filename" | tr '/' '*')
            ;;
        episode)
            local show_title season_num episode_num episode_title season_folder
            show_title=$(echo "$response" | xmlstarlet sel -t -v "//Video/@grandparentTitle" 2>/dev/null)
            season_num=$(echo "$response" | xmlstarlet sel -t -v "//Video/@parentIndex" 2>/dev/null)
            episode_num=$(echo "$response" | xmlstarlet sel -t -v "//Video/@index" 2>/dev/null)
            episode_title=$(echo "$response" | xmlstarlet sel -t -v "//Video/@title" 2>/dev/null)
            season_folder=$(echo "$response" | xmlstarlet sel -t -v "//Video/@parentTitle" 2>/dev/null)

            season_num=$(printf "%02d" "$season_num")
            episode_num=$(printf "%02d" "$episode_num")

            # Create display versions with slashes
            display_filename="${show_title} - S${season_num}E${episode_num} - ${episode_title}${original_ext}"

            # Create safe versions with asterisks for filesystem
            local show_title_safe season_folder_safe episode_title_safe
            show_title_safe=$(echo "$show_title" | tr '/' '*')
            season_folder_safe=$(echo "$season_folder" | tr '/' '*')
            episode_title_safe=$(echo "$episode_title" | tr '/' '*')

            relative_path="${show_title_safe}/${season_folder_safe}"
            safe_filename="${show_title_safe} - S${season_num}E${episode_num} - ${episode_title_safe}${original_ext}"
            ;;
        music)
            local artist album track_num track_title
            artist=$(echo "$response" | xmlstarlet sel -t -v "//Track/@grandparentTitle" 2>/dev/null)
            album=$(echo "$response" | xmlstarlet sel -t -v "//Track/@parentTitle" 2>/dev/null)
            track_num=$(echo "$response" | xmlstarlet sel -t -v "//Track/@index" 2>/dev/null)
            track_title=$(echo "$response" | xmlstarlet sel -t -v "//Track/@title" 2>/dev/null)

            track_num=$(printf "%02d" "$track_num")

            # Create display version with slashes
            display_filename="${artist} - ${album} - ${track_num} - ${track_title}${original_ext}"

            # Create safe versions with asterisks for filesystem
            local artist_safe album_safe track_title_safe
            artist_safe=$(echo "$artist" | tr '/' '*')
            album_safe=$(echo "$album" | tr '/' '*')
            track_title_safe=$(echo "$track_title" | tr '/' '*')

            relative_path="${artist_safe}/${album_safe}"
            safe_filename="${artist_safe} - ${album_safe} - ${track_num} - ${track_title_safe}${original_ext}"
            ;;
        *)
            echo "Unsupported media type for download"
            return 1
            ;;
    esac

    # Decode &amp; and strip characters unsafe in filenames
    display_filename=$(echo "$display_filename" | sanitize_name)
    safe_filename=$(echo "$safe_filename" | sanitize_name)
    [[ -n "$relative_path" ]] && relative_path=$(echo "$relative_path" | sanitize_name)

    local target_dir
    case "$media_type" in
        movie)
            target_dir="${MOVIES_DIR}"
            ;;
        episode)
            target_dir="${SHOWS_DIR}/${relative_path}"
            ;;
        music)
            target_dir="${MUSIC_DIR}/${relative_path}"
            ;;
    esac

    mkdir -p "$target_dir"

    echo "Downloading: ${display_filename}"
    echo "Destination: ${target_dir}/${safe_filename}"

    if curl -# -L \
        -H @"$(plex_headers)" \
        --progress-bar \
        -o "${target_dir}/${safe_filename}" \
        "$media_url"; then
        echo "Download completed successfully!"
        link_download "${target_dir}/${safe_filename}" "$media_type" "$media_key" "$response" &&
            keep_plex_position "${target_dir}/${safe_filename}" "$media_key" "$response"
    else
        echo "Download failed!"
        return 1
    fi

    read -r -p "Press Enter to continue..."
}

# Build a filesystem-safe path by sanitizing each '/'-separated component.
safe_join_path() {
    local result="" part parts
    IFS='/' read -ra parts <<< "$1"
    for part in "${parts[@]}"; do
        part=$(echo "$part" | tr '/' '*' | sanitize_name)
        if [ -z "$result" ]; then
            result="$part"
        else
            result="$result/$part"
        fi
    done
    printf '%s' "$result"
}

# Find the downloaded copy of a title, if there is one. Names go through the
# same sanitize_name as in download_media, so a title with a colon or quotes
# still matches the file it was saved as.
check_local_file() {
    local media_type="$1"
    local title="$2"
    local additional_path="$3"
    local search_dir
    local found_file=""

    case "$media_type" in
        episode)
            search_dir="${SHOWS_DIR}/$(safe_join_path "$additional_path")"

            # Convert title to use asterisks for filesystem matching
            local safe_title
            safe_title=$(echo "$title" | tr '/' '*' | sanitize_name)

            if [[ -d "$search_dir" ]]; then
                if [[ "$safe_title" =~ ^(.+)[[:space:]]-[[:space:]]S([0-9]+)E([0-9]+)[[:space:]]-[[:space:]] ]]; then
                    while IFS= read -r -d $'\0' file; do
                        local basename_file basename_no_ext
                        basename_file=$(basename "$file")
                        basename_no_ext="${basename_file%.*}"

                        if [[ "$basename_no_ext" == "$safe_title" ]]; then
                            found_file="$file"
                            break
                        fi
                    done < <(find "$search_dir" -type f \( -iname "*.mkv" -o -iname "*.mp4" -o -iname "*.avi" \) -print0)
                fi
            fi
            ;;

        movie)
            search_dir="${MOVIES_DIR}"
            local safe_title
            safe_title=$(echo "$title" | tr '/' '*' | sanitize_name)

            while IFS= read -r -d $'\0' file; do
                local basename_file basename_no_ext
                basename_file=$(basename "$file")
                basename_no_ext="${basename_file%.*}"

                if [[ "$basename_no_ext" == "$safe_title" ]]; then
                    found_file="$file"
                    break
                fi
            done < <(find "$search_dir" -type f \( -iname "*.mkv" -o -iname "*.mp4" -o -iname "*.avi" \) -print0)
            ;;

        music)
            local path_parts
            IFS='/' read -ra path_parts <<< "$additional_path"
            search_dir="${MUSIC_DIR}/$(safe_join_path "$additional_path")"

            if [[ -d "$search_dir" ]]; then
                if [[ "$title" =~ ^([0-9]+)\.[[:space:]](.*)$ ]]; then
                    local track_num track_name
                    track_num=$(printf "%02d" "${BASH_REMATCH[1]}")
                    track_name="${BASH_REMATCH[2]}"

                    local safe_name
                    safe_name=$(echo "${path_parts[0]} - ${path_parts[1]} - ${track_num} - ${track_name}" |
                                tr '/' '*' | sanitize_name)

                    while IFS= read -r -d $'\0' file; do
                        local basename_file
                        basename_file=$(basename "$file")

                        if [[ "${basename_file%.*}" == "$safe_name" ]]; then
                            found_file="$file"
                            break
                        fi
                    done < <(find "$search_dir" -type f \( -iname "*.mp3" -o -iname "*.flac" -o -iname "*.m4a" \) -print0)
                fi
            fi
            ;;
    esac

    echo "$found_file"
}

handle_media() {
    local media_key="$1"
    local media_type="$2"
    local title="$3"

    send_kept_positions

    local response
    response=$(curl -s -H @"$(plex_headers)" "${PLEX_URL}/library/metadata/${media_key}")

    local display_title formatted_title check_path
    case "$media_type" in
        music)
            local artist album artist_safe album_safe
            artist=$(echo "$response" | xmlstarlet sel -t -v "//Track/@grandparentTitle" 2>/dev/null)
            album=$(echo "$response" | xmlstarlet sel -t -v "//Track/@parentTitle" 2>/dev/null)

            # Convert artist and album names to use asterisks for filesystem operations
            artist_safe=$(echo "$artist" | tr '/' '*')
            album_safe=$(echo "$album" | tr '/' '*')

            # Keep original names for display
            display_title="$artist - $album - $title"
            # Use safe versions for filesystem operations
            formatted_title="$title"
            if [[ "$formatted_title" =~ ^([0-9]+)\.[[:space:]](.*)$ ]]; then
                local track_num track_name
                track_num="${BASH_REMATCH[1]}"
                track_name="${BASH_REMATCH[2]}"
                formatted_title="${track_num}. ${track_name}"
            fi
            formatted_title=$(echo "$formatted_title" | tr '/' '*')
            check_path="${artist_safe}/${album_safe}"
            ;;
        episode)
            local show_title season_num episode_num episode_title season_folder
            show_title=$(echo "$response" | xmlstarlet sel -t -v "//Video/@grandparentTitle" 2>/dev/null)
            season_num=$(echo "$response" | xmlstarlet sel -t -v "//Video/@parentIndex" 2>/dev/null)
            episode_num=$(echo "$response" | xmlstarlet sel -t -v "//Video/@index" 2>/dev/null)
            episode_title=$(echo "$response" | xmlstarlet sel -t -v "//Video/@title" 2>/dev/null)
            season_folder=$(echo "$response" | xmlstarlet sel -t -v "//Video/@parentTitle" 2>/dev/null)

            season_num=$(printf "%02d" "$season_num")
            episode_num=$(printf "%02d" "$episode_num")

            # Keep original name for display
            display_title="${show_title} - S${season_num}E${episode_num} - ${episode_title}"
            display_title=$(sed 's/&amp;/\&/g' <<< "$display_title")

            # Create safe versions for filesystem
            local show_title_safe season_folder_safe episode_title_safe
            show_title_safe=$(echo "$show_title" | tr '/' '*')
            season_folder_safe=$(echo "$season_folder" | tr '/' '*')
            episode_title_safe=$(echo "$episode_title" | tr '/' '*')

            formatted_title="${show_title_safe} - S${season_num}E${episode_num} - ${episode_title_safe}"
            formatted_title="${formatted_title//&amp;/&}"

            check_path="${show_title_safe}/${season_folder_safe}"
            check_path="${check_path//&amp;/&}"
            ;;
        movie)
            # Keep original name for display
            display_title="$title"
            # Create safe version for filesystem
            formatted_title=$(echo "$title" | tr '/' '*')
            check_path=""
            ;;
        *)
            echo "Unsupported media type"
            return 1
            ;;
    esac

    local local_file
    local_file=$(check_local_file "$media_type" "$formatted_title" "$check_path")
    if [[ -n "$local_file" ]]; then
        link_old_download "$local_file" "$media_type" "$media_key" "$response"
        keep_plex_position "$local_file" "$media_key" "$response"
    fi

    local action_prompt="Select Action for: $display_title"
    # Plex only sends a position for titles that were stopped partway. For music
    # that means libraries with "Store track progress" turned on.
    local position resume_time resume_seconds=0 from_start=""
    position=$(echo "$response" | xmlstarlet sel -t -v "(//Video | //Track)[1]/@viewOffset" 2>/dev/null)
    if resume_time=$(format_time "$position"); then
        resume_seconds=$((10#$position / 1000))
        # Next to a Resume choice, say that the plain ones start over.
        from_start=" (from the beginning)"
    fi

    local action_options="Play from Plex${from_start}\nDownload"
    [[ -n "$resume_time" ]] && action_options="Resume from ${resume_time}\n${action_options}"

    if [[ -n "$local_file" ]]; then
        action_options="Play Local File${from_start}\n${action_options}"
        [[ -n "$resume_time" ]] && action_options="Resume Local File from ${resume_time}\n${action_options}"
    fi

    local action
    action=$(echo -e "${action_options}\nCancel" | fzf_menu --reverse --header="$action_prompt" --prompt="Choose action > ")

    case "$action" in
        "Resume Local File from "*)
            clear
            play_media "$media_key" "$media_type" "$display_title" "$resume_seconds" "$local_file"
            ;;
        "Play Local File"*)
            clear
            play_media "$media_key" "$media_type" "$display_title" 0 "$local_file"
            ;;
        "Resume from "*)
            clear
            play_media "$media_key" "$media_type" "$display_title" "$resume_seconds"
            ;;
        "Play from Plex"*)
            clear
            play_media "$media_key" "$media_type" "$display_title"
            ;;
        "Download")
            clear
            download_media "$media_key" "$media_type" "$display_title"
            ;;
        *)
            return 0
            ;;
    esac
}

# List the libraries of one type (movie, show or artist) as "title|key" rows.
# The type is the last field, so a library's name can't be mistaken for it.
get_libraries_of_type() {
    local wanted="$1" row
    while IFS= read -r row; do
        [[ "${row##*|}" == "$wanted" ]] || continue
        row="${row%|*}"
        printf '%s|%s\n' "${row#*|}" "${row%%|*}"
    done < <(get_libraries)
}

# Show "title|ID" rows in a menu and remember which one was picked.
# Sets PICKED_ID and PICKED_TITLE, or returns 1 if nothing was picked.
#
# The ID travels with its row, hidden in front of the title. Looking the title
# up again afterwards would go wrong for titles with characters like * or [ ],
# and for two items with the same name.
pick_item() {
    local rows="$1" header="$2" prompt="$3"
    local choice
    PICKED_ID=""
    PICKED_TITLE=""

    # The ID is everything after the last |, since a title can contain one too.
    choice=$(LC_ALL=C sed -E 's/^(.*)\|([^|]*)$/\2\t\1/' <<< "$rows" |
             fzf_menu --reverse --delimiter='\t' --with-nth=2.. \
                 --header="$header" --prompt="$prompt")
    [[ -z "$choice" ]] && return 1

    PICKED_ID="${choice%%$'\t'*}"
    PICKED_TITLE="${choice#*$'\t'}"
}

continue_watching_menu() {
    while true; do
        local items message=""
        if ! items=$(get_continue_watching); then
            message="Could not get the list from your Plex server"
        elif [[ -z "$items" ]]; then
            message="Nothing in progress"
        fi

        if [[ -n "$message" ]]; then
            echo "< Go back" | fzf_menu --reverse --header="$message" --disabled
            clear
            return
        fi

        if ! pick_item "$items" "Continue Watching" "Search Continue Watching > "; then
            clear
            return
        fi

        # Each ID looks like movie:123. Take the progress back off the title,
        # since a movie's title is also how its downloaded copy is found.
        handle_media "${PICKED_ID#*:}" "${PICKED_ID%%:*}" "${PICKED_TITLE%  \[*}"
    done
}

select_media() {
    local library_type="$1"

    case "$library_type" in
        movie)
            local libraries
            libraries=$(get_libraries_of_type "movie")

            if [[ -z "$libraries" ]]; then
                echo "No movie libraries found."
                return 1
            fi

            local lib_count
            lib_count=$(echo "$libraries" | wc -l)

            while true; do
                local lib_key

                if [[ $lib_count -eq 1 ]]; then
                    lib_key="${libraries##*|}"
                else
                    if ! pick_item "$libraries" "Select Movie Library" "Search Movie Libraries > "; then
                        return 1
                    fi

                    lib_key="$PICKED_ID"
                fi

                while true; do
                    local movies
                    movies=$(get_library_contents "$lib_key")

                    if [[ "$movies" == "EMPTY_LIBRARY" ]]; then
                        echo -e "< Go back" | fzf_menu --reverse --header="Library Empty" --disabled
                        clear
                        if [[ $lib_count -eq 1 ]]; then
                            return 1
                        else
                            break
                        fi
                    fi

                    if ! pick_item "$movies" "Select Movie" "Search Movies > "; then
                        if [[ $lib_count -eq 1 ]]; then
                            return 1
                        else
                            break
                        fi
                    fi

                    local chosen_movie="$PICKED_TITLE"
                    local movie_key="$PICKED_ID"

                    handle_media "$movie_key" "movie" "$chosen_movie"
                done
            done
            ;;

        show)
            local libraries
            libraries=$(get_libraries_of_type "show")

            if [[ -z "$libraries" ]]; then
                echo "No TV show libraries found."
                return 1
            fi

            local lib_count
            lib_count=$(echo "$libraries" | wc -l)

            while true; do
                local lib_key

                if [[ $lib_count -eq 1 ]]; then
                    lib_key="${libraries##*|}"
                else
                    if ! pick_item "$libraries" "Select TV Show Library" "Search TV Show Libraries > "; then
                        return 1
                    fi

                    lib_key="$PICKED_ID"
                fi

                while true; do
                    local shows
                    shows=$(get_library_contents "$lib_key")

                    if [[ "$shows" == "EMPTY_LIBRARY" ]]; then
                        echo -e "< Go back" | fzf_menu --reverse --header="Library Empty" --disabled
                        clear
                        if [[ $lib_count -eq 1 ]]; then
                            return 1
                        else
                            break
                        fi
                    fi

                    if ! pick_item "$shows" "Select TV Show" "Search TV Shows > "; then
                        if [[ $lib_count -eq 1 ]]; then
                            return 1
                        else
                            break
                        fi
                    fi

                    local chosen_show="$PICKED_TITLE"
                    local show_key="$PICKED_ID"

                    while true; do
                        local seasons next_episode
                        seasons=$(get_seasons "$show_key")
                        next_episode=$(get_next_episode "$show_key") &&
                            seasons="${next_episode}"$'\n'"${seasons}"

                        if ! pick_item "$seasons" "TV Show: $chosen_show
Select Season" "Search Seasons > "; then
                            break
                        fi

                        # Only the next episode's ID has a type in front.
                        if [[ "$PICKED_ID" == episode:* ]]; then
                            handle_media "${PICKED_ID#episode:}" "episode" "$PICKED_TITLE"
                            continue
                        fi

                        local chosen_season="$PICKED_TITLE"
                        local season_key="$PICKED_ID"

                        while true; do
                            local episodes
                            episodes=$(get_episodes "$season_key")

                            if ! pick_item "$episodes" "TV Show: $chosen_show
Season: $chosen_season
Select Episode" "Search Episodes > "; then
                                break
                            fi

                            local chosen_episode="$PICKED_TITLE"
                            local episode_key="$PICKED_ID"

                            local episode_title="$chosen_show - $chosen_season - $chosen_episode"
                            handle_media "$episode_key" "episode" "$episode_title"
                        done
                    done
                done
            done
            ;;

        music)
            local libraries
            libraries=$(get_libraries_of_type "artist")

            if [[ -z "$libraries" ]]; then
                echo "No music libraries found."
                return 1
            fi

            local lib_count
            lib_count=$(echo "$libraries" | wc -l)

            while true; do
                local lib_key

                if [[ $lib_count -eq 1 ]]; then
                    lib_key="${libraries##*|}"
                else
                    if ! pick_item "$libraries" "Select Music Library" "Search Music Libraries > "; then
                        return 1
                    fi

                    lib_key="$PICKED_ID"
                fi

                while true; do
                    local artists
                    artists=$(get_library_contents "$lib_key")

                    if [[ "$artists" == "EMPTY_LIBRARY" ]]; then
                        echo -e "< Go back" | fzf_menu --reverse --header="Library Empty" --disabled
                        clear
                        if [[ $lib_count -eq 1 ]]; then
                            return 1
                        else
                            break
                        fi
                    fi

                    if ! pick_item "$artists" "Select Artist" "Search Artists > "; then
                        if [[ $lib_count -eq 1 ]]; then
                            return 1
                        else
                            break
                        fi
                    fi

                    local chosen_artist="$PICKED_TITLE"
                    local artist_key="$PICKED_ID"

                    while true; do
                        local albums
                        albums=$(get_albums "$artist_key")

                        if ! pick_item "$albums" "Artist: $chosen_artist
Select Album" "Search Albums > "; then
                            break
                        fi

                        local chosen_album="$PICKED_TITLE"
                        local album_key="$PICKED_ID"

                        while true; do
                            local tracks
                            tracks=$(get_tracks "$album_key")

                            if ! pick_item "$tracks" "Artist: $chosen_artist
Album: $chosen_album
Select Track" "Search Tracks > "; then
                                break
                            fi

                            local chosen_track="$PICKED_TITLE"
                            local track_key="$PICKED_ID"

                            local track_title="$chosen_track"
                            handle_media "$track_key" "music" "$track_title"
                        done
                    done
                done
            done
            ;;

        *)
            echo "Unsupported media type"
            return 1
            ;;
    esac
}

# The menu for when the server can't be reached.
offline_menu() {
    local choice status
    choice=$(printf '%s\n' "Downloads" "Try Again" "Help" "----------" "Quit" |
        fzf_menu --reverse --header="Can't reach ${PLEX_SERVER_NAME:-your Plex server} | Your downloads still work" \
            --prompt="Search Menu > ")
    status=$?

    # ESC quits, as in the main menu.
    if [[ -z "$choice" ]]; then
        clear
        [[ $status -eq 130 ]] && exit 0
        return
    fi

    case "$choice" in
        Downloads) downloads_menu ;;
        "Try Again")
            clear
            # Starting up couldn't ask plex.tv if the sign-in is still valid.
            [[ "$CREDENTIAL_SOURCE" == "config" ]] && account_token_revoked && sign_in_again
            check_plex_credentials
            clear_cache
            clear
            ;;
        Help) display_help ;;
        Quit) exit 0 ;;
    esac
}

main_menu() {
    send_kept_positions

    local choice
    local items="Continue Watching\nMovies\nTV Shows\nMusic\nDownloads\n----------\n"
    if [[ "$CREDENTIAL_SOURCE" == "config" ]]; then
        items+="Switch Server\nSign Out\n"
    fi
    items+="Update\nHelp\n----------\nQuit"

    local header="Select Media Type"
    [[ -n "$PLEX_SERVER_NAME" ]] && header="Server: ${PLEX_SERVER_NAME} | Select Media Type"

    choice=$(echo -e "$items" | fzf_menu --reverse --header="$header" --prompt="Search Menu > ")
    local status=$?

    # There is no menu to go back to from here, so ESC quits. Pressing Enter on
    # a search with no matches also picks nothing, but should not quit.
    if [[ -z "$choice" ]]; then
        clear
        [[ $status -eq 130 ]] && exit 0
        return
    fi

    case "$choice" in
        "Continue Watching") continue_watching_menu ;;
        Movies) select_media "movie" ;;
        "TV Shows") select_media "show" ;;
        Music) select_media "music" ;;
        Downloads) downloads_menu ;;
        "Switch Server")
            clear
            if switch_server; then
                check_plex_credentials
            else
                read -r -p "Press Enter to continue..."
            fi
            clear
            ;;
        "Sign Out")
            clear
            sign_out
            exit 0
            ;;
        Update)
            echo "Checking for updates..."
            update_script
            read -r -p "Press Enter to continue..."
            clear
            ;;
        Help) display_help ;;
        "----------")
            # Do nothing for the separator
            ;;
        Quit) exit 0 ;;
        *)
            echo "Invalid selection"
            sleep 1
            clear
            ;;
    esac
}

main() {
    local action=""
    while getopts "hvulso" opt; do
        case ${opt} in
            h )
                show_help
                exit 0
                ;;
            v )
                show_version
                exit 0
                ;;
            u )
                update_script
                exit 0
                ;;
            l ) action="sign_in" ;;
            s ) action="switch_server" ;;
            o ) action="sign_out" ;;
            \? )
                echo "Invalid Option: -$OPTARG" 1>&2
                show_help
                exit 1
                ;;
        esac
    done
    shift $((OPTIND -1))

    check_dependencies
    trap remove_header_files EXIT
    # Sent by fzf_menu when Ctrl+C is pressed in a menu.
    trap 'clear; exit 130' USR1
    remove_old_backups

    case "$action" in
        sign_in)
            load_credentials
            if [[ "$CREDENTIAL_SOURCE" == "script" ]]; then
                # Switch from the typed token. If that fails, CLIX carries on
                # with the typed token, so there is no need to stop.
                switch_to_sign_in
            else
                plex_sign_in || exit 1
            fi
            ;;
        switch_server)
            load_credentials
            switch_server || exit 1
            ;;
        sign_out)
            load_credentials
            sign_out
            exit $?
            ;;
        *)
            ensure_credentials
            ;;
    esac

    check_plex_credentials
    create_download_dirs
    remove_old_records
    clear_cache

    clear
    echo "-------------------------------------------------------------------------"
    echo "CLIX v${VERSION}"
    echo "Tip: Press ESC to go back to previous menu, or select Help for more info"
    echo "-------------------------------------------------------------------------"
    sleep 2
    clear

    while true; do
        if [[ "$OFFLINE" == true ]]; then
            offline_menu
        else
            main_menu
        fi
    done
}

main "$@"
