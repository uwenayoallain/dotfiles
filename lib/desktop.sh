#!/usr/bin/env bash

# GNOME desktop settings stored as dconf dumps in dconf/.
# Each file is named after the dconf path it covers, with '/' written as ':'.

DCONF_DIR="$DOTFILES_DIR/dconf"

# dconf paths that are worth carrying to a new machine. Everything else is
# either machine-specific (monitors, window positions) or a default.
DCONF_PATHS=(
    /org/gnome/terminal/
    /org/gnome/Ptyxis/
    /org/gnome/shell/extensions/tiling-assistant/
    /org/gnome/desktop/interface/
    /org/gnome/desktop/wm/keybindings/
    /org/gnome/settings-daemon/plugins/media-keys/
    /org/gnome/shell/extensions/dash-to-dock/
    /org/gnome/settings-daemon/plugins/power/
    /org/gnome/desktop/session/
    /org/gnome/desktop/sound/
    /org/gnome/mutter/
    /org/gnome/nautilus/preferences/
)
# Left out on purpose: desktop/input-sources (names input methods that may not
# be installed), desktop/background and desktop/screensaver (file paths),
# settings-daemon/plugins/color (stores the machine's coordinates), and
# desktop/remote-desktop (certificate paths).

dconf_file_for() {
    echo "$DCONF_DIR/$(echo "${1#/}" | tr '/' ':' | sed 's/:$//').ini"
}

dump_dconf() {
    command_exists dconf || { print_warning "dconf not available"; return 0; }
    mkdir -p "$DCONF_DIR"
    local path file
    for path in "${DCONF_PATHS[@]}"; do
        file=$(dconf_file_for "$path")
        if dconf dump "$path" > "$file" 2>/dev/null && [ -s "$file" ]; then
            # This repo is public and the dump is loaded on other machines: a
            # value holding a home path is personal and would not resolve.
            if grep -qF "$HOME/" "$file"; then
                rm -f "$file"
                print_warning "$path holds a path under $HOME, not dumped"
            else
                print_info "Dumped $path"
            fi
        else
            rm -f "$file"
        fi
    done
}

load_dconf() {
    print_step "Restoring GNOME settings"

    if ! command_exists dconf; then
        print_warning "dconf not available, skipping GNOME settings"
        return 0
    fi

    local path file present=0 loaded_terminal=false
    for path in "${DCONF_PATHS[@]}"; do
        file=$(dconf_file_for "$path")
        [ -f "$file" ] || continue
        # Already identical: nothing to load.
        if [ "$(dconf dump "$path" 2>/dev/null)" = "$(cat "$file")" ]; then
            present=$((present + 1))
            continue
        fi
        print_info "Loading $path"
        [ "$path" = /org/gnome/terminal/ ] && loaded_terminal=true
        if [ "$DRY_RUN" = true ]; then
            print_dry "dconf load $path < $file"
        else
            dconf load "$path" < "$file" || print_warning "Failed to load $path, continuing"
        fi
    done
    print_present "$present" "GNOME settings groups"

    if [ "$loaded_terminal" = true ]; then
        print_warning "Terminal profiles are restored by UUID — pick the Catppuccin profile as default in Preferences"
    fi
    return 0
}

install_vscode_extensions() {
    print_step "Installing VS Code extensions"

    if ! command_exists code; then
        print_warning "code command not found, skipping extensions"
        return 0
    fi

    local files=()
    tier_manifests files vscode
    [ ${#files[@]} -eq 0 ] && return 0

    local extensions=()
    read_manifest extensions "${files[@]}"

    local installed ext present=0
    installed=$(code --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]')
    for ext in "${extensions[@]}"; do
        if grep -qx "$(tr '[:upper:]' '[:lower:]' <<< "$ext")" <<< "$installed"; then
            present=$((present + 1))
            continue
        fi
        print_info "Installing extension $ext..."
        run code --install-extension "$ext" --force \
            || print_warning "Could not install $ext, continuing"
    done

    print_present "$present" "VS Code extensions"
    return 0
}
