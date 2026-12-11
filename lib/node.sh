#!/usr/bin/env bash

# Vite+ (Node versions), and the global packages listed in packages/*/{npm,pnpm,bun}.txt.


install_node() {
    print_step "Installing Node toolchain"

    # Vite+ manages Node: versions, the global default, and the node/npm/npx
    # shims in ~/.vite-plus/bin. One manager, so there is never a second Node
    # whose global packages shadow or hide the first one's.
    if [ -d "$HOME/.vite-plus" ]; then
        mark_present "Vite+"
        # vp-update.timer keeps it current from here on; this catches a
        # machine that has been off for a while.
        run "$HOME/.vite-plus/bin/vp" upgrade --silent || print_warning "vp upgrade failed, continuing on the installed Vite+"
    else
        print_info "Installing Vite+..."
        shielded bash -c "curl -fsSL https://viteplus.dev/install.sh | bash" \
            || { print_warning "Vite+ install failed, skipping the Node toolchain"; return 0; }
    fi
    export VP_HOME="$HOME/.vite-plus"
    export PATH="$VP_HOME/bin:$PATH:$VP_HOME/fallback-bin"

    if command_exists node; then
        mark_present "node $(node --version)"
    else
        run vp env default lts || print_warning "Could not set up Node LTS with Vite+"
    fi

    remove_corepack_wrappers

    if command_exists bun; then
        mark_present "bun"
    else
        print_info "Installing bun..."
        shielded bash -c "curl -fsSL https://bun.sh/install | bash"
    fi
    export BUN_INSTALL="$HOME/.bun"
    export PATH="$BUN_INSTALL/bin:$PATH"

    export PNPM_HOME="$HOME/.local/share/pnpm"
    [ -d "$PNPM_HOME" ] || run mkdir -p "$PNPM_HOME"
    export PATH="$PNPM_HOME:$PNPM_HOME/bin:$PATH"

    # Through Vite+, not `npm install -g`: an npm global lives inside one Node
    # version's directory and drops off PATH when the default Node moves on.
    install_globals npm vp install -g
    install_globals pnpm pnpm add -g
    install_globals bun bun add -g

    flush_present "node tools"
}

# pnpm, pnpx, yarn and yarnpkg come from Vite+'s own shims in
# ~/.vite-plus/fallback-bin (Vite+ 1.4+). Node 25+ no longer bundles corepack,
# so the corepack wrappers earlier versions of this repo wrote to ~/.local/bin
# fail, and they shadow the working shims: remove them.
remove_corepack_wrappers() {
    local tool removed=()
    for tool in pnpm pnpx yarn yarnpkg; do
        grep -q 'exec corepack' "$HOME/.local/bin/$tool" 2>/dev/null || continue
        run rm -f "$HOME/.local/bin/$tool"
        removed+=("$tool")
    done
    [ ${#removed[@]} -gt 0 ] && print_info "Removed corepack wrappers: ${removed[*]}"
    mark_present "pnpm/yarn via Vite+"
    return 0
}

# install_globals <manifest-name> <install command...>
install_globals() {
    local manager=$1
    shift
    local install_cmd=("$@")


    command_exists "$manager" || {
        print_warning "$manager not found, skipping its global packages"
        return 0
    }

    local files=()
    tier_manifests files "$manager"
    [ ${#files[@]} -eq 0 ] && return 0

    local packages=()
    read_manifest packages "${files[@]}"
    [ ${#packages[@]} -eq 0 ] && return 0

    local pkg installed
    case $manager in
        # `|| true`: a failing lister must not abort the run under set -e.
        npm) installed=$(vp list -g --json 2>/dev/null | jq -r '.[].name' 2>/dev/null || true) ;;
        pnpm) installed=$(pnpm ls -g --depth=0 --parseable 2>/dev/null | sed 's#.*/node_modules/##' || true) ;;
        bun) installed=$(bun pm ls -g 2>/dev/null | sed -n 's/^[├└]── \(.*\)@[^@]*$/\1/p' || true) ;;
    esac
    local entry bin
    for entry in "${packages[@]}"; do
        # Manifest lines may name the command a package provides:
        # "@openai/codex codex". Present on PATH counts as installed,
        # whichever node or tool put it there.
        read -r pkg bin <<< "$entry"
        if grep -qxF -- "$pkg" <<< "$installed" || { [ -n "$bin" ] && command_exists "$bin"; }; then
            mark_present "$pkg"
            continue
        fi
        print_info "$manager: installing $pkg..."
        run "${install_cmd[@]}" "$pkg" || print_warning "$manager install $pkg failed, continuing"
    done
}
