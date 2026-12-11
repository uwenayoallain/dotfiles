# Apps installed by hand on the old machine

These are on the current PC but were installed from a downloaded file rather
than a repository, so `install.sh` cannot fetch them reliably — the download
URLs are version-pinned and change with every release. Grab the current build
from the vendor page after the automated install finishes.

| App | Where it came from | Notes |
| --- | --- | --- |
| Zen Browser (`/opt/zen`) | <https://zen-browser.app/download/> | Tarball extracted to `/opt/zen`; the `.desktop` entry is stowed from `applications/`. |
| Waterfox | <https://www.waterfox.net/download/> | |
| Recordly AppImage | vendor download | Lives in `~/Applications`; AppImageLauncher registers it. |
| Terax AppImage | vendor download | Lives in `~/Applications`. |
| ScreenRec | <https://screenrec.com> | Repo is present in `sources.list.d` on the old machine but no package is currently installed. |
| T3 Code AppImage | <https://t3.codes> | Lives in `~/Applications`; `t3-update` keeps it current. |
| ArtCraft, GridCraft, WordCraft AppImages | vendor download | Live in `~/Applications`. |
| Android Studio (`/opt/android-studio`) | <https://developer.android.com/studio> | Tarball extracted to `/opt`. |
| XnView MP (`/opt/XnView`) | <https://www.xnview.com/en/xnviewmp/> | `.deb` from the vendor page. |
| RStudio | <https://posit.co/download/rstudio-desktop/> | `.deb`; R itself comes from the `dev` tier. |
| Steam | <https://store.steampowered.com/about/> | The vendor `.deb` adds its own apt repository and the 32-bit libraries. |
| voiceio | <https://github.com/Hugo0/voiceio> | Dictation. Its own setup creates the user service, the IBus input source and the Ctrl+Alt+V shortcut. |
| Hermes agent, Lastbook, LinOffice | vendor installers | Live under `~/.hermes`, `~/.local/opt` and `~/.local/bin/linoffice`. |
| cua-driver | its own installer | `app-updates` keeps it current; it links its skill into `~/.agents/skills` itself. |

## Not tracked on purpose

`appimagelauncherd.service` is **not** in the `systemd/` stow package. The unit
ships with the AppImageLauncher package and is enabled as a symlink into
`/opt/appimagelauncher.AppDir/`, so a tracked copy would both conflict with
stow and hardcode a path that belongs to the vendor. Installing the package
(the `desktop` tier does this) sets it up.

## Accounts and licences to re-enter

TablePlus licence key, AnyDesk unattended-access password, ngrok authtoken,
Tailscale login, GitHub CLI login, and the AI CLI logins (Claude, Codex,
Antigravity, OpenCode, CodeRabbit).

Also: Ubuntu Pro (`sudo pro attach`, for Livepatch and ESM), the Plex server
claim, ProtonVPN, Steam, Docker registries, the Cloudflare tunnel login, and
the RDP password (`grdctl rdp set-credentials`).

## Settings changed by hand

Not scripted because each one is a security trade-off to make per machine:

- GDM automatic login (`/etc/gdm3/custom.conf`, `AutomaticLoginEnable=True`),
  which the remote desktop needs to have a session after a reboot.
- Default apps (`~/.config/mimeapps.list`) and autostart entries
  (`~/.config/autostart`), which name whatever is installed.
