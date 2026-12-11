#!/usr/bin/env bash

# Re-read the live system and report what has drifted from the manifests.
#
#   ./bin/snapshot.sh            # report only
#   ./bin/snapshot.sh --write    # also copy live config files back into the repo
#                                # and write new packages into packages/unsorted/
#
# Tier assignments are curated by hand, so this never rewrites the tier files.
# Anything new lands in packages/unsorted/ for you to file into the right tier.

set -eo pipefail

# Byte order for every sort and comm below. Ubuntu 26.04 ships uutils
# coreutils, whose sort follows the locale while comm compares bytes, so under
# en_US.UTF-8 comm rejects sort's own output and the report dies at the first
# comparison.
export LC_ALL=C

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$DOTFILES_DIR/lib/common.sh"
# shellcheck source=../lib/desktop.sh
. "$DOTFILES_DIR/lib/desktop.sh"

WRITE=false
[ "${1:-}" = "--write" ] && WRITE=true

ACTIVE_TIERS=(core dev desktop optional)
UNSORTED="$PACKAGES_DIR/unsorted"

# Base-system packages that come with Ubuntu itself. They show up in
# `apt-mark showmanual` but reinstalling them on a fresh system is pointless
# and, for the boot and kernel ones, actively risky.
#
# It also skips the hand-downloaded .deb apps tracked in
# packages/desktop/manual.md, which no repository can supply, the packages
# lib/apps.sh installs from a release file, and libraries that an installer
# marked manual on the way to something else: the Playwright browser
# dependencies and the 32-bit GL stack Steam pulls in.
APT_IGNORE_RE='^(.*:i386$|balena-etcher|steam-|protonvpn-stable-release|lib(asound2|atk|atspi|c6$|cairo2|cups2|dbus-1|drm2|egl1|fontconfig1|freetype6|gbm1|gl1|glib2|llvm|nspr4|nss3|nvidia-gl|pango|x11-6|xcb1|xcomposite1|xdamage1|xext6|xfixes3|xkbcommon0|xrandr2)|fonts-(freefont-ttf|ipafont-gothic|tlwg-loma-otf|unifont|wqy-zenhei)|xfonts-(cyrillic|scalable)|openssl$|systemd-resolved|gnome-shell-ubuntu-extensions|appimagelauncher|jdk-21|opencode|open-code|rstudio|xnview|ubuntu-|linux-generic|linux-image|linux-headers|grub-|shim-|efibootmgr|language-pack|ibus-|lib(chewing|m17n|marisa|otf|opencc|pinyin)|m17n-db|zfs-initramfs|bsdutils|dash|diffutils|findutils|grep|gzip|hostname|init$|login$|ncurses-|cups|wpasupplicant|cpu-checker|python3-netifaces|uuid-runtime|ca-certificates|apt-transport-https|dirmngr|gpg$|file$|procps$)'

# Names the private overlay asks this report to leave alone, one
# "<manifest-name> <package>" per line. Personal tools belong to no public
# manifest, and without this they would show up as drift forever.
SNAPSHOT_IGNORE="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/snapshot-ignore"

# private_ignored <manifest-name>: prints the names ignored for that manifest.
private_ignored() {
    [ -f "$SNAPSHOT_IGNORE" ] || return 0
    awk -v m="$1" '$1 == m && $2 != "" {print $2}' "$SNAPSHOT_IGNORE"
}

# compare <label> <manifest-name> [<ignore regex>] <live list on stdin>
# The ignore regex is applied to both sides so filtered base-system packages
# do not show up as "in a manifest but not installed".
compare() {
    local label=$1 manager=$2 ignore_re=${3:-}
    local live_file
    live_file=$(mktemp)
    sort -u | grep -vxF -f <(private_ignored "$manager") > "$live_file" || true

    local files=()
    tier_manifests files "$manager"
    local tracked=()
    read_manifest tracked "${files[@]}"

    local tracked_file
    tracked_file=$(mktemp)
    printf '%s\n' "${tracked[@]}" | awk 'NF {print $1}' | sort -u > "$tracked_file"

    if [ -n "$ignore_re" ]; then
        grep -vE "$ignore_re" "$tracked_file" > "$tracked_file.f" || true
        mv "$tracked_file.f" "$tracked_file"
    fi

    local added removed
    added=$(comm -23 "$live_file" "$tracked_file")
    removed=$(comm -13 "$live_file" "$tracked_file")

    if [ -z "$added" ] && [ -z "$removed" ]; then
        print_success "$label: in sync"
    else
        echo -e "${YELLOW}$label:${NC}"
        [ -n "$added" ] && echo "$added" | sed 's/^/    + on this machine, not in any manifest: /'
        [ -n "$removed" ] && echo "$removed" | sed 's/^/    - in a manifest, not installed here:  /'
        if [ "$WRITE" = true ] && [ -n "$added" ]; then
            mkdir -p "$UNSORTED"
            echo "$added" > "$UNSORTED/$manager.txt"
            print_info "Wrote $UNSORTED/$manager.txt"
        fi
    fi

    rm -f "$live_file" "$tracked_file"
}

print_step "Package manifests"

apt-mark showmanual 2>/dev/null | grep -vE "$APT_IGNORE_RE" | compare "apt" apt "$APT_IGNORE_RE"

if command_exists brew; then
    brew leaves 2>/dev/null | compare "brew" brew
fi

if command_exists snap; then
    snap list 2>/dev/null | tail -n +2 | awk '$1 !~ /^(bare|core[0-9]*|gnome-|gtk-common-themes|mesa-|snapd|snap-store|firmware-updater|snapd-desktop-integration|gaming-graphics-|canonical-livepatch|desktop-security-center|prompting-client|firefox)/ {print $1}' \
        | compare "snap" snap
fi

if command_exists flatpak; then
    flatpak list --app --columns=application 2>/dev/null | compare "flatpak" flatpak
fi

if command_exists code; then
    code --list-extensions 2>/dev/null | compare "vscode" vscode
fi

if command_exists uv; then
    uv tool list 2>/dev/null | awk '/^[a-z0-9]/ {print $1}' | compare "uv tools" uv
fi

if command_exists vp && command_exists jq; then
    vp list -g --json 2>/dev/null | jq -r '.[].name' 2>/dev/null | compare "Vite+ globals" npm
fi

if command_exists pnpm; then
    pnpm ls -g --depth=0 --parseable 2>/dev/null | sed -n 's#.*/node_modules/##p' \
        | grep -vx pnpm | compare "pnpm globals" pnpm
fi

if command_exists claude; then
    # The manifest mixes "marketplace <name> <repo>" lines with plugin ids, so
    # compare() cannot read it: its first column would be the word itself.
    plugin_files=()
    tier_manifests plugin_files claude-plugins
    plugin_entries=()
    read_manifest plugin_entries "${plugin_files[@]}"
    tracked_plugins=$(printf '%s\n' "${plugin_entries[@]}" | awk '$1 != "marketplace" && NF {print $1}' | sort -u)
    live_plugins=$(claude plugin list 2>/dev/null | sed -n 's/^ *❯ *//p' | grep -vE '@(synced|builtin)$' | sort -u || true)
    added=$(comm -23 <(echo "$live_plugins") <(echo "$tracked_plugins"))
    removed=$(comm -13 <(echo "$live_plugins") <(echo "$tracked_plugins"))
    if [ -z "$added" ] && [ -z "$removed" ]; then
        print_success "claude plugins: in sync"
    else
        echo -e "${YELLOW}claude plugins:${NC}"
        [ -n "$added" ] && echo "$added" | sed 's/^/    + on this machine, not in any manifest: /'
        [ -n "$removed" ] && echo "$removed" | sed 's/^/    - in a manifest, not installed here:  /'
    fi
fi

print_step "Tracked config files"

# repo path : live path
CONFIG_PAIRS=(
    "bashrc/.bashrc:$HOME/.bashrc"
    "bashrc/.bash_profile:$HOME/.bash_profile"
    "bashrc/.profile:$HOME/.profile"
    "bashrc/.inputrc:$HOME/.inputrc"
    "gitconfig/.gitconfig:$HOME/.gitconfig"
    "ssh/.ssh/config:$HOME/.ssh/config"
    "agents/.claude/settings.json:$HOME/.claude/settings.json"
    "agents/.claude/CLAUDE.md:$HOME/.claude/CLAUDE.md"
    "agents/.gemini/settings.json:$HOME/.gemini/settings.json"
    "agents/.gemini/GEMINI.md:$HOME/.gemini/GEMINI.md"
    "opencode/opencode/opencode.jsonc:$HOME/.config/opencode/opencode.jsonc"
    "vscode/Code/User/settings.json:$HOME/.config/Code/User/settings.json"
    "vscode/Code/User/keybindings.json:$HOME/.config/Code/User/keybindings.json"
    "vscode/Code/User/mcp.json:$HOME/.config/Code/User/mcp.json"
    "localbin/.local/bin/fix-pc-sleep:$HOME/.local/bin/fix-pc-sleep"
    "localbin/.local/bin/pc-freeze-guard:$HOME/.local/bin/pc-freeze-guard"
    "localbin/.local/bin/pc-background-gate:$HOME/.local/bin/pc-background-gate"
    "localbin/.local/bin/pc-watch:$HOME/.local/bin/pc-watch"
    "localbin/.local/bin/pc-status:$HOME/.local/bin/pc-status"
    "localbin/.local/bin/pc-fix:$HOME/.local/bin/pc-fix"
    "localbin/.local/bin/vp-update:$HOME/.local/bin/vp-update"
    "localbin/.local/bin/app-updates:$HOME/.local/bin/app-updates"
    "localbin/.local/bin/antigravity-update:$HOME/.local/bin/antigravity-update"
    "localbin/.local/bin/t3-code:$HOME/.local/bin/t3-code"
    "localbin/.local/bin/t3-update:$HOME/.local/bin/t3-update"
    "localbin/.local/bin/screen-privacy:$HOME/.local/bin/screen-privacy"
    "localbin/.local/bin/screen-privacy-watch:$HOME/.local/bin/screen-privacy-watch"
    "localbin/.local/lib/pc/gauges.sh:$HOME/.local/lib/pc/gauges.sh"
    "systemd/systemd/user/pc-watch.service:$HOME/.config/systemd/user/pc-watch.service"
    "systemd/systemd/user/background.slice:$HOME/.config/systemd/user/background.slice"
    "systemd/systemd/user/pc-freeze-guard.service:$HOME/.config/systemd/user/pc-freeze-guard.service"
    "systemd/systemd/user/pc-freeze-guard.timer:$HOME/.config/systemd/user/pc-freeze-guard.timer"
    "systemd/systemd/user/vp-update.service:$HOME/.config/systemd/user/vp-update.service"
    "systemd/systemd/user/vp-update.timer:$HOME/.config/systemd/user/vp-update.timer"
    "systemd/systemd/user/screen-privacy-watch.service:$HOME/.config/systemd/user/screen-privacy-watch.service"
)

drifted=0
for pair in "${CONFIG_PAIRS[@]}"; do
    repo="$DOTFILES_DIR/${pair%%:*}"
    live="${pair#*:}"
    [ -e "$live" ] || continue
    # A symlink back into this repo means stow owns it and it cannot drift.
    if [ -L "$live" ] && [ "$(readlink -f "$live")" = "$(readlink -f "$repo")" ]; then
        continue
    fi
    if ! diff -q "$repo" "$live" &> /dev/null; then
        echo -e "${YELLOW}    drifted:${NC} ${live#"$HOME"/}"
        drifted=$((drifted + 1))
        if [ "$WRITE" = true ]; then
            mkdir -p "$(dirname "$repo")"
            cp -p "$live" "$repo"
            print_info "Copied into ${pair%%:*}"
        fi
    fi
done
[ "$drifted" -eq 0 ] && print_success "All tracked config files match the repo"

print_step "Agent skills"
# The skills CLI owns the store: packages/*/skills.txt lists what to install
# and from where, and the CLI's lock file says what is installed. Only skills
# that came from nowhere (no lock entry) are kept as files in skills/.
skill_lock=""
for candidate in "${XDG_STATE_HOME:-$HOME/.local/state}/skills/.skill-lock.json" "$HOME/.agents/.skill-lock.json"; do
    [ -f "$candidate" ] && { skill_lock="$candidate"; break; }
done
if [ -n "$skill_lock" ] && command_exists jq; then
    jq -r '.skills | keys[]' "$skill_lock" | compare "skills" skills
    if [ "$WRITE" = true ] && [ -f "$UNSORTED/skills.txt" ]; then
        # compare() wrote bare names; add the source each one came from.
        while IFS= read -r name; do
            [ -n "$name" ] || continue
            printf '%s  %s\n' "$name" "$(jq -r --arg k "$name" '.skills[$k].source // ""' "$skill_lock")"
        done < "$UNSORTED/skills.txt" > "$UNSORTED/skills.txt.tmp"
        mv "$UNSORTED/skills.txt.tmp" "$UNSORTED/skills.txt"
    fi
    # Real directories with no lock entry were put there by hand. A symlink is
    # another tool's skill (it manages its own copy), so it is left alone.
    locked=$(jq -r '.skills | keys[]' "$skill_lock" | sort)
    by_hand=$(find "$HOME/.agents/skills" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null | sort | comm -23 - <(echo "$locked"))
    kept=$(find "$DOTFILES_DIR/skills/.agents/skills" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null | sort)
    missing=$(comm -23 <(echo "$by_hand") <(echo "$kept"))
    if [ -z "$missing" ]; then
        print_success "Hand-written skills are all in skills/"
    else
        echo "$missing" | sed 's/^/    + hand-written, not in the repo: /'
        if [ "$WRITE" = true ]; then
            while IFS= read -r name; do
                [ -n "$name" ] || continue
                cp -rp "$HOME/.agents/skills/$name" "$DOTFILES_DIR/skills/.agents/skills/$name"
                print_info "Copied $name into skills/ (stow links it back on the next setup)"
            done <<< "$missing"
        fi
    fi
else
    print_info "No skills lock file found, skipping"
fi

print_step "GNOME settings"
if [ "$WRITE" = true ]; then
    dump_dconf
else
    print_info "Run with --write to refresh the dconf dumps"
fi

echo ""
if [ "$WRITE" = true ]; then
    print_success "Snapshot written. Review 'git diff', then file anything in packages/unsorted/ into a tier."
else
    print_success "Snapshot complete (read-only). Re-run with --write to apply."
fi
