#!/usr/bin/env bash

# Remote desktop over Tailscale: reach this machine's GNOME session by RDP
# from another device on the tailnet, while nothing else on the network can
# connect. Optional tier, because it changes who can log in and stops the lid
# from suspending the machine.
#
#   ./install.sh --only remote
#
# What it sets up
#   RDP firewall   port 3389 accepts tailscale0 and loopback only
#   SSH            sshd listens on this machine's Tailscale addresses only
#   Lid            closing the lid does not suspend, so the session stays up
#   Backlight      the video group may write the backlight, so screen-privacy
#                  can black the panel without sudo
#   Privacy        screen-privacy-watch darkens the panel and sends sound to
#                  the client for as long as one is connected
#
# Left to do by hand, because it takes a password:
#   grdctl rdp set-credentials <user> <password> && grdctl rdp enable
#
# Uses write_root_file, ensure_enabled and reload_if_changed from tuning.sh.

RDP_PORT=3389

# The `sh -c` body that opens (start) or closes (stop) the RDP rules. Every
# rule is deleted before it is inserted, so starting twice never stacks them.
rdp_rules() {
    local mode=$1 bin rule out=""
    local rules=(
        "-i tailscale0 -p tcp --dport $RDP_PORT -j ACCEPT"
        "-i lo -p tcp --dport $RDP_PORT -j ACCEPT"
        "! -i tailscale0 -p tcp --dport $RDP_PORT -j DROP"
    )
    for bin in /usr/sbin/iptables /usr/sbin/ip6tables; do
        for rule in "${rules[@]}"; do
            out+="$bin -D INPUT $rule 2>/dev/null; "
        done
        [ "$mode" = start ] || continue
        local position=1
        for rule in "${rules[@]}"; do
            out+="$bin -I INPUT $position $rule; "
            position=$((position + 1))
        done
    done
    if [ "$mode" = start ]; then
        printf '%s' "${out%; }"
    else
        printf '%strue' "$out"
    fi
}

remote_rdp_firewall() {
    write_root_file /etc/systemd/system/rdp-tailscale-only.service 0644 <<EOF || true
[Unit]
Description=Restrict RDP ($RDP_PORT) to Tailscale interface only
After=network-online.target tailscaled.service
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c '$(rdp_rules start)'
ExecStop=/bin/sh -c '$(rdp_rules stop)'

[Install]
WantedBy=multi-user.target
EOF
    reload_if_changed
    ensure_enabled rdp-tailscale-only.service --now
}

# sshd on the Tailscale addresses only. The addresses belong to this machine,
# so the file is generated here and never stored in the repo.
remote_ssh() {
    local v4 v6
    v4=$(tailscale ip -4 2>/dev/null | head -n1 || true)
    v6=$(tailscale ip -6 2>/dev/null | head -n1 || true)
    if [ -z "$v4" ] || [ -z "$v6" ]; then
        print_warning "Tailscale has no address yet: run 'sudo tailscale up', then './install.sh --only remote' again"
        return 0
    fi

    local file=/etc/ssh/sshd_config.d/10-tailscale-only.conf
    # The /48 is Tailscale's own IPv6 range; 100.64.0.0/10 its IPv4 range.
    if write_root_file "$file" 0644 <<EOF
# SSH is reachable only over Tailscale, so only devices on the tailnet can log in.
# ssh.socket already sets FreeBind=yes, which lets these bind at boot before
# tailscaled has brought the addresses up.
ListenAddress $v4
ListenAddress [$v6]

# Second layer, in case a listener is ever widened again: refuse any login that
# does not come from a Tailscale address.
AllowUsers $USER@100.64.0.0/10 $USER@fd7a:115c:a1e0::/48
EOF
    then
        [ "$DRY_RUN" = true ] && return 0
        # A config sshd rejects would lock out the next login: take it back.
        if ! sudo sshd -t; then
            sudo rm -f "$file"
            print_warning "sshd rejected $file, removed it again"
            return 0
        fi
        # ssh.socket's listeners are generated from sshd_config.
        sudo systemctl daemon-reload
        sudo systemctl restart ssh.socket || print_warning "Could not restart ssh.socket"
    fi
    return 0
}

remote_lid_and_backlight() {
    write_root_file /etc/systemd/logind.conf.d/10-lid.conf 0644 <<'EOF' || true
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF

    if write_root_file /etc/udev/rules.d/90-backlight.rules 0644 <<'EOF'
SUBSYSTEM=="backlight", KERNEL=="*", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"
EOF
    then
        run sudo udevadm control --reload
        run sudo udevadm trigger --subsystem-match=backlight
    fi
    return 0
}

remote_user_services() {
    command_exists systemctl || return 0

    if systemctl --user is-enabled gnome-remote-desktop.service &> /dev/null; then
        mark_present "gnome-remote-desktop"
    elif systemctl --user cat gnome-remote-desktop.service &> /dev/null; then
        run systemctl --user enable --now gnome-remote-desktop.service \
            || print_warning "Could not enable gnome-remote-desktop"
    else
        print_warning "gnome-remote-desktop is not installed (desktop tier), skipping"
    fi

    # The unit has no [Install] section (see the unit file), so it is wired to
    # default.target here instead of with `enable`.
    local unit=screen-privacy-watch.service
    if [ ! -x "$HOME/.local/bin/screen-privacy-watch" ]; then
        print_warning "screen-privacy-watch is not stowed yet: run the stow module, then this one again"
    elif [ -e "$HOME/.config/systemd/user/default.target.wants/$unit" ]; then
        mark_present "$unit"
    else
        run systemctl --user add-wants default.target "$unit" \
            && run systemctl --user start "$unit" \
            || print_warning "Could not enable $unit"
    fi

    if command_exists grdctl && ! grdctl status 2>/dev/null | grep -A1 '^RDP:' | grep -q 'enabled'; then
        print_info "RDP is not switched on yet: grdctl rdp set-credentials <user> <password> && grdctl rdp enable"
    fi
    return 0
}

install_remote_access() {
    print_step "Remote desktop over Tailscale"
    local before=${TUNING_PRESENT:-0}
    remote_rdp_firewall
    remote_ssh
    remote_lid_and_backlight
    remote_user_services
    print_present "$(( ${TUNING_PRESENT:-0} - before ))" "remote access files"
    flush_present "services"
    return 0
}
