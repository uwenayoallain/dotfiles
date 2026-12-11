#!/usr/bin/env bash

# Agent skills and Claude Code plugins.
#
# The skills CLI (`npx skills`) owns the store in ~/.agents/skills: it
# installs each skill from its GitHub source, records it in a lock file, and
# updates it later. packages/*/skills.txt says which skills to install and
# from where. Only skills with no source (written by hand) are kept as files,
# in the skills/ stow package.
#
# skills.map then decides which agents see which skills, for the agents the
# CLI does not link by itself.

SKILL_STORE="$HOME/.agents/skills"

# Install every skill in packages/*/skills.txt that is not in the store yet,
# with one CLI call per source repository.
install_skill_store() {
    print_step "Installing agent skills"

    local files=()
    tier_manifests files skills
    [ ${#files[@]} -eq 0 ] && return 0
    local entries=()
    read_manifest entries "${files[@]}"

    local entry skill source present=0
    local -A missing=()
    for entry in "${entries[@]}"; do
        read -r skill source <<< "$entry"
        if [ -z "$source" ]; then
            print_warning "skills.txt: '$skill' has no source, skipping"
            continue
        fi
        if [ -e "$SKILL_STORE/$skill" ]; then
            present=$((present + 1))
            continue
        fi
        missing[$source]+=" $skill"
    done

    if [ ${#missing[@]} -gt 0 ] && ! command_exists npx; then
        print_warning "npx not found, skipping ${#missing[@]} skill source(s); run the node module first"
        missing=()
    fi

    local args
    for source in "${!missing[@]}"; do
        args=()
        for skill in ${missing[$source]}; do
            args+=(--skill "$skill")
        done
        print_info "Installing from $source:${missing[$source]}"
        # stdin from /dev/null: the CLI must never stop at a prompt.
        run npx --yes skills add "$source" --global --yes "${args[@]}" < /dev/null \
            || print_warning "Could not install skills from $source, continuing"
    done

    print_present "$present" "skills in the store"
    attach_agent_rules
    return 0
}

# Some skill repositories also ship a short rule meant for every session, with
# an installer that writes it into each agent's global instruction file.
# packages/*/agent-rules.txt lists those installers, one URL per line. Each one
# takes --check (exit 0 when the rule is attached everywhere) and --no-skills
# (attach only).
attach_agent_rules() {
    local files=()
    tier_manifests files agent-rules
    [ ${#files[@]} -eq 0 ] && return 0
    local urls=()
    read_manifest urls "${files[@]}"

    local url script
    for url in "${urls[@]}"; do
        script=$(mktemp)
        if ! curl -fsSL --max-time 20 "$url" -o "$script"; then
            print_warning "Could not fetch $url, skipping its rules"
            rm -f "$script"
            continue
        fi
        # --check only reads, so it runs in a dry run too.
        if bash "$script" --check &> /dev/null; then
            mark_present "rules from ${url#https://raw.githubusercontent.com/}"
        else
            print_info "Attaching always-on rules from $url"
            run bash "$script" --no-skills || print_warning "Could not attach rules from $url, continuing"
        fi
        rm -f "$script"
    done
    flush_present "agent rules"
    return 0
}

link_skills() {
    print_step "Linking agent skills"

    if [ ! -d "$SKILL_STORE" ] && [ "$DRY_RUN" != true ]; then
        print_warning "$SKILL_STORE is missing, nothing to link"
        return 0
    fi

    local map="" tier
    for tier in "${ACTIVE_TIERS[@]}"; do
        [ -f "$PACKAGES_DIR/$tier/skills.map" ] && map="$PACKAGES_DIR/$tier/skills.map"
    done
    if [ -z "$map" ]; then
        print_warning "No skills.map in the active tiers, skipping"
        return 0
    fi

    local line target_dir token entry
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        [ -z "$line" ] && continue

        target_dir="$HOME/${line%%:*}"

        # "all" stands for every skill in the store, "!name" takes one out.
        local wanted=() unwanted=()
        for token in ${line#*:}; do
            case $token in
                all)
                    for entry in "$SKILL_STORE"/*/; do
                        [ -d "$entry" ] && wanted+=("$(basename "$entry")")
                    done
                    ;;
                '!'*) unwanted+=("${token#!}") ;;
                *) wanted+=("$token") ;;
            esac
        done

        [ -d "$target_dir" ] || run mkdir -p "$target_dir"
        local skill linked=() unlinked=() ok=0
        for skill in "${wanted[@]}"; do
            case " ${unwanted[*]} " in
                *" $skill "*) continue ;;
            esac
            if [ ! -d "$SKILL_STORE/$skill" ] && [ "$DRY_RUN" != true ]; then
                print_warning "Skill '$skill' is not in the store, skipping"
                continue
            fi
            # Resolved paths: the skills CLI writes relative links, this
            # function absolute ones, and both are correct.
            if [ -e "$target_dir/$skill" ] \
                && [ "$(readlink -f "$target_dir/$skill")" = "$(readlink -f "$SKILL_STORE/$skill")" ]; then
                ok=$((ok + 1))
                continue
            fi
            run ln -sfn "$SKILL_STORE/$skill" "$target_dir/$skill"
            linked+=("$skill")
        done
        # Only ever removes a link into the store, never a real directory.
        for skill in "${unwanted[@]}"; do
            [ -L "$target_dir/$skill" ] || continue
            case "$(readlink -f "$target_dir/$skill")" in
                "$(readlink -f "$SKILL_STORE")"/*) ;;
                *) continue ;;
            esac
            run rm "$target_dir/$skill"
            unlinked+=("$skill")
        done
        [ ${#linked[@]} -gt 0 ] && print_info "Linked into ${target_dir#"$HOME"/}: ${linked[*]}"
        [ ${#unlinked[@]} -gt 0 ] && print_info "Unlinked from ${target_dir#"$HOME"/}: ${unlinked[*]}"
        print_present "$ok" "skills in ${target_dir#"$HOME"/}"
    done < "$map"
    return 0
}

install_claude_plugins() {
    print_step "Installing Claude Code plugins"

    if ! command_exists claude; then
        print_warning "claude not found, skipping plugins"
        return 0
    fi

    local files=()
    tier_manifests files claude-plugins
    if [ ${#files[@]} -eq 0 ]; then
        return 0
    fi

    local entries=()
    read_manifest entries "${files[@]}"

    local entry have_markets have_plugins present=0
    have_markets=$(claude plugin marketplace list 2>/dev/null | sed -n 's/^ *❯ *//p')
    have_plugins=$(claude plugin list 2>/dev/null | sed -n 's/^ *❯ *//p')
    for entry in "${entries[@]}"; do
        read -ra parts <<< "$entry"
        if [ "${parts[0]}" = "marketplace" ]; then
            grep -qxF "${parts[1]}" <<< "$have_markets" && { present=$((present + 1)); continue; }
            print_info "Adding marketplace ${parts[1]}..."
            run claude plugin marketplace add "${parts[2]}" \
                || print_warning "Could not add marketplace ${parts[1]}, continuing"
        fi
    done

    for entry in "${entries[@]}"; do
        read -ra parts <<< "$entry"
        [ "${parts[0]}" = "marketplace" ] && continue
        grep -qxF "${parts[0]}" <<< "$have_plugins" && { present=$((present + 1)); continue; }
        print_info "Installing plugin ${parts[0]}..."
        run claude plugin install "${parts[0]}" \
            || print_warning "Could not install ${parts[0]}, continuing"
    done

    print_present "$present" "Claude Code plugins and marketplaces"
    return 0
}

install_agent_skills() {
    install_skill_store
    link_skills
    install_claude_plugins
}
