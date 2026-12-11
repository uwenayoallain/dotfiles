#!/usr/bin/env bash

# Third-party apt repositories and apt package installation.

KEYRINGS_DIR=/etc/apt/keyrings
SOURCES_DIR=/etc/apt/sources.list.d

apt_codename() {
    . /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}"
}

# Major release number, for vendors whose suite is named after the Ubuntu
# version rather than its codename (TablePlus: debian/24, debian/26).
apt_release() {
    . /etc/os-release && echo "${VERSION_ID%%.*}"
}

# True when some active source points apt at <url>, whatever it is named
# (.list or deb822 .sources, written by us, the vendor, or by hand). Disabled
# sources do not count: a release upgrade turns third-party repos off with
# `Enabled: no`, a .disabled suffix, or a comment, and an update should turn
# them back on. Presence is decided by URL, not file name, because a second
# entry for the same repo with a different Signed-By makes every `apt update`
# fail.
repo_configured() {
    local url=${1%/} file
    while IFS= read -r file; do
        case $file in
            /etc/apt/sources.list|*.list|*.sources) ;;
            *) continue ;;
        esac
        awk -v want="$url" '
            BEGIN { RS = ""; FS = "\n" }
            {
                if (index($0, want) == 0) next
                disabled = 0; active = 0
                for (i = 1; i <= NF; i++) {
                    line = $i
                    if (tolower(line) ~ /^[[:space:]]*enabled:[[:space:]]*no([[:space:]]|$)/) disabled = 1
                    if (line ~ /^[[:space:]]*deb(-src)?[[:space:]]/ && index(line, want)) active = 1
                    if (line ~ /^[[:space:]]*URIs:[[:space:]]/ && index(line, want)) active = 1
                }
                if (active && !disabled) found = 1
            }
            END { exit(found ? 0 : 1) }
        ' "$file" && return 0
    done < <(grep -rlsF -- "$url" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null)
    return 1
}

# add_repo <name> <key-url> <source-line>
# Downloads and dearmors the signing key, then writes the source list.
# Skips when the URL is already active in any source file.
add_repo() {
    local name=$1 key_url=$2 source_line=$3
    local keyring="$KEYRINGS_DIR/$name.gpg"
    local list="$SOURCES_DIR/$name.list"

    local url
    url=$(grep -oE 'https?://[^ ]+' <<< "$source_line" | head -1)
    if [ -n "$url" ] && repo_configured "$url"; then
        APT_REPOS_PRESENT=$(( ${APT_REPOS_PRESENT:-0} + 1 ))
        return 0
    fi

    print_info "Adding apt repo '$name'..."
    run sudo install -m 0755 -d "$KEYRINGS_DIR"
    if [ "$DRY_RUN" = true ]; then
        print_dry "curl $key_url | gpg --dearmor > $keyring"
        print_dry "echo '$source_line' > $list"
        return 0
    fi

    if ! curl -fsSL "$key_url" | sudo gpg --dearmor --yes -o "$keyring"; then
        print_warning "Could not fetch the signing key for '$name', skipping this repo"
        sudo rm -f "$keyring"
        return 0
    fi
    sudo chmod a+r "$keyring"
    echo "$source_line" | sudo tee "$list" > /dev/null
    APT_NEEDS_UPDATE=true
}

# add_vendor_repo <name> <key> <keyring-path> <sources-file> <sources-content>
# For vendors whose own package (re)writes its repo file on install: Chrome,
# ChatGPT, Helium. The keyring and deb822 file are written at exactly the
# paths and with the same Signed-By the vendor uses, so the package updates
# them in place. A second copy elsewhere with a different Signed-By would make
# every `apt update` fail.
# <key> is a URL, or a file name under packages/keyrings/ for vendors that
# publish no fetchable key.
add_vendor_repo() {
    local name=$1 key=$2 keyring=$3 sources=$4 content=$5
    local url
    url=$(grep -oE 'https?://[^ ]+' <<< "$content" | head -1)
    if [ -n "$url" ] && repo_configured "$url"; then
        APT_REPOS_PRESENT=$(( ${APT_REPOS_PRESENT:-0} + 1 ))
        return 0
    fi

    print_info "Adding apt repo '$name'..."
    if [ "$DRY_RUN" = true ]; then
        print_dry "install key $key -> $keyring; write $sources"
        return 0
    fi
    case "$key" in
        http*) curl -fsSL "$key" ;;
        *) cat "$PACKAGES_DIR/keyrings/$key" ;;
    esac | sudo gpg --dearmor --yes -o "$keyring" \
        || { print_warning "Could not install the key for '$name', skipping"; sudo rm -f "$keyring"; return 0; }
    sudo chmod a+r "$keyring"
    printf '%s\n' "$content" | sudo tee "$sources" > /dev/null
    APT_NEEDS_UPDATE=true
}

# deb822 body for a single-suite amd64 repo.
deb822() {
    printf 'X-Repolib-Name: %s\nTypes: deb\nURIs: %s\nSuites: %s\nComponents: main\nArchitectures: amd64\nSigned-By: %s' "$1" "$2" "$3" "$4"
}

install_apt_repos() {
    [ "${APT_QUIET:-false}" = true ] || print_step "Configuring apt repositories"
    local codename release
    codename=$(apt_codename)
    release=$(apt_release)
    local arch
    arch=$(dpkg --print-architecture)

    local base=() pkg
    for pkg in ca-certificates curl gnupg apt-transport-https; do
        dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null | grep -qx installed || base+=("$pkg")
    done
    if [ ${#base[@]} -gt 0 ]; then
        run sudo apt-get update
        run sudo apt-get install -y "${base[@]}"
    fi

    add_repo docker \
        "https://download.docker.com/linux/ubuntu/gpg" \
        "deb [arch=$arch signed-by=$KEYRINGS_DIR/docker.gpg] https://download.docker.com/linux/ubuntu $codename stable"

    add_repo github-cli \
        "https://cli.github.com/packages/githubcli-archive-keyring.gpg" \
        "deb [arch=$arch signed-by=$KEYRINGS_DIR/github-cli.gpg] https://cli.github.com/packages stable main"

    add_vendor_repo google-chrome "https://dl.google.com/linux/linux_signing_key.pub" \
        /usr/share/keyrings/google-chrome.gpg "$SOURCES_DIR/google-chrome.sources" \
        "$(deb822 "Google Chrome" https://dl.google.com/linux/chrome-stable/deb/ stable /usr/share/keyrings/google-chrome.gpg)"


    add_vendor_repo vscode "https://packages.microsoft.com/keys/microsoft.asc" \
        /usr/share/keyrings/microsoft.gpg "$SOURCES_DIR/vscode.sources" \
        "Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64,arm64,armhf
Signed-By: /usr/share/keyrings/microsoft.gpg"

    add_repo ngrok \
        "https://ngrok-agent.s3.amazonaws.com/ngrok.asc" \
        "deb [signed-by=$KEYRINGS_DIR/ngrok.gpg] https://ngrok-agent.s3.amazonaws.com buster main"

    add_repo tailscale \
        "https://pkgs.tailscale.com/stable/ubuntu/$codename.noarmor.gpg" \
        "deb [signed-by=$KEYRINGS_DIR/tailscale.gpg] https://pkgs.tailscale.com/stable/ubuntu $codename main"

    add_repo tableplus \
        "https://deb.tableplus.com/apt.tableplus.com.gpg.key" \
        "deb [arch=amd64 signed-by=$KEYRINGS_DIR/tableplus.gpg] https://deb.tableplus.com/debian/$release tableplus main"

    add_repo cran \
        "https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc" \
        "deb [signed-by=$KEYRINGS_DIR/cran.gpg] https://cloud.r-project.org/bin/linux/ubuntu $codename-cran40/"

    add_repo claude-desktop \
        "https://downloads.claude.ai/claude-desktop/apt/stable/claude-desktop-archive-keyring.asc" \
        "deb [arch=amd64,arm64 signed-by=$KEYRINGS_DIR/claude-desktop.gpg] https://downloads.claude.ai/claude-desktop/apt/stable stable main"


    add_repo antigravity \
        "https://us-central1-apt.pkg.dev/doc/repo-signing-key.gpg" \
        "deb [signed-by=$KEYRINGS_DIR/antigravity.gpg] https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/ antigravity-debian main"

    add_repo anydesk \
        "https://keys.anydesk.com/repos/DEB-GPG-KEY" \
        "deb [arch=amd64 signed-by=$KEYRINGS_DIR/anydesk.gpg] http://deb.anydesk.com/ all main"


    add_repo cloudflared \
        "https://pkg.cloudflare.com/cloudflare-main.gpg" \
        "deb [signed-by=$KEYRINGS_DIR/cloudflared.gpg] https://pkg.cloudflare.com/cloudflared any main"

    add_vendor_repo helium helium.asc /usr/share/keyrings/helium.gpg "$SOURCES_DIR/helium.list" \
        "deb [signed-by=/usr/share/keyrings/helium.gpg] https://pkg.helium.computer/deb stable main"

    add_vendor_repo chatgpt chatgpt-archive-keyring.asc \
        /usr/share/keyrings/chatgpt-archive-keyring.gpg "$SOURCES_DIR/chatgpt.sources" \
        "$(deb822 ChatGPT https://persistent.oaistatic.com/codex-app-prod/linux/deb stable /usr/share/keyrings/chatgpt-archive-keyring.gpg)"

    add_vendor_repo plexmediaserver "https://downloads.plex.tv/plex-keys/PlexSign.v2.key" \
        /usr/share/keyrings/plexmediaserver.v2.gpg "$SOURCES_DIR/plexmediaserver.list" \
        "deb [signed-by=/usr/share/keyrings/plexmediaserver.v2.gpg] https://repo.plex.tv/deb/ public main"

    # Same keyring path and file the protonvpn-stable-release package uses.
    add_vendor_repo protonvpn "https://repo.protonvpn.com/debian/public_key.asc" \
        /usr/share/keyrings/protonvpn-stable-archive-keyring.gpg "$SOURCES_DIR/protonvpn-stable.sources" \
        "Types: deb
URIs: https://repo.protonvpn.com/debian
Suites: stable
Components: main
Signed-By: /usr/share/keyrings/protonvpn-stable-archive-keyring.gpg"

    [ "${APT_QUIET:-false}" = true ] || print_present "${APT_REPOS_PRESENT:-0}" "apt repositories"
    if [ "${APT_NEEDS_UPDATE:-false}" = true ] && [ "${APT_SKIP_UPDATE:-false}" != true ]; then
        run sudo apt-get update -qq
    fi
    return 0
}

# Let unattended-upgrades keep the third-party repos in auto-update.txt
# current, so apps like VS Code never need a manual download again.
configure_auto_updates() {
    local files=() patterns=() p body
    tier_manifests files auto-update
    read_manifest patterns "${files[@]}"
    [ ${#patterns[@]} -gt 0 ] || return 0
    body="// Managed by dotfiles (lib/apt.sh, packages/*/auto-update.txt).
Unattended-Upgrade::Origins-Pattern {"
    for p in "${patterns[@]}"; do body+=$'\n'"    \"$p\";"; done
    body+=$'\n'"};"
    local file=/etc/apt/apt.conf.d/52dotfiles-auto-update
    if [ "$(cat "$file" 2>/dev/null)" = "$body" ]; then
        print_present "${#patterns[@]}" "auto-updating repositories"
        return 0
    fi
    if [ "$DRY_RUN" = true ]; then
        print_dry "write $file (${#patterns[@]} auto-updating repositories)"
        return 0
    fi
    printf '%s\n' "$body" | sudo tee "$file" > /dev/null
    command_exists unattended-upgrade || sudo apt-get install -y unattended-upgrades
    print_success "Auto-updates on for: ${patterns[*]}"
}

install_apt_packages() {
    print_step "Installing apt packages"

    local files=()
    tier_manifests files apt
    if [ ${#files[@]} -eq 0 ]; then
        print_warning "No apt manifests for the active tiers, skipping"
        return 0
    fi

    local packages=()
    read_manifest packages "${files[@]}"

    # Only what is not installed yet. One dpkg-query for the whole list.
    local installed todo=() pkg
    installed=$(dpkg-query -W -f='${binary:Package} ${db:Status-Status}\n' 2>/dev/null \
        | awk '$2 == "installed" {sub(/:.*/, "", $1); print $1}')
    for pkg in "${packages[@]}"; do
        grep -qxF -- "$pkg" <<< "$installed" || todo+=("$pkg")
    done
    print_present $(( ${#packages[@]} - ${#todo[@]} )) "apt packages"

    if [ ${#todo[@]} -gt 0 ]; then
        # Refresh the index only when something is about to be installed.
        run sudo apt-get update -qq
    fi

    # Split the list so one unavailable package cannot abort the whole install.
    local available=() missing=()
    for pkg in "${todo[@]}"; do
        if [ "$DRY_RUN" = true ] || apt-cache show "$pkg" &> /dev/null; then
            available+=("$pkg")
        else
            missing+=("$pkg")
        fi
    done

    if [ ${#available[@]} -gt 0 ]; then
        print_info "Installing ${#available[@]} apt packages: ${available[*]}"
        run sudo apt-get install -y "${available[@]}"
    fi

    if [ ${#missing[@]} -gt 0 ]; then
        print_warning "Not available from any configured repository: ${missing[*]}"
        print_warning "See packages/desktop/manual.md for the ones that need a hand-download"
    fi

    # Ubuntu ships bat as batcat; the shell config aliases `cat` to `bat`.
    if command_exists batcat && ! command_exists bat; then
        run sudo ln -sf /usr/bin/batcat /usr/local/bin/bat
    fi

    if command_exists docker && ! grep -qw docker < <(id -nG "$USER"); then
        run sudo usermod -aG docker "$USER"
        print_warning "Log out and back in for docker group membership to take effect"
    fi

    print_success "apt packages installed"
}
