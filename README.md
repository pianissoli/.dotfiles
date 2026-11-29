# .dotfiles

Arch Linux + i3 (startx on TTY1), py3status, rofi, picom, dunst, alacritty.

## Setup on a new machine

```sh
sudo pacman -S --needed git
git clone https://github.com/pianissoli/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles && ./setup.sh
```

`setup.sh` runs as your normal user (it asks for sudo when needed) and can be
repeated without side effects. Steps, in order:

| Step       | What it does                                                      |
|------------|-------------------------------------------------------------------|
| `locale`   | Generates `en_US.UTF-8` and `pt_BR.UTF-8`                         |
| `keymap`   | Sets the X11 keyboard layout (`br`/`abnt2`) system-wide           |
| `yay`      | Installs yay (AUR helper) if missing                              |
| `packages` | Installs everything from `install.txt` via yay                    |
| `services` | Enables NetworkManager, bluetooth and docker                      |
| `groups`   | Adds the user to the `docker` group                               |
| `flatpak`  | Adds the Flathub remote                                           |
| `keyring`  | Configures PAM to unlock gnome-keyring at login                   |
| `stow`     | Creates the symlinks in home; conflicting files go to `~/.dotfiles-backup/` |

To run only some steps: `./setup.sh stow` or `./setup.sh services groups`.
List them with `./setup.sh --list`.

Secrets and local settings go in `~/.bashrc.local` (outside git).

## arch-autoinstall integration

This repo can be installed unattended by
[arch-autoinstall](https://github.com/pianissoli/arch-autoinstall), a custom
Arch ISO. The installer reads the manifest `autoinstall.conf` at the repo root.
It is parsed, not sourced: only `KEY="value"` lines are read, with no shell
expansion, and `#` comments are allowed.

| Key                            | Meaning                                                                 | Value here      |
|--------------------------------|-------------------------------------------------------------------------|-----------------|
| `AUTOINSTALL_PACKAGES`         | Package list (relative to repo root). Official-repo packages are installed with pacstrap; the rest (AUR) are left to the chroot hook | `install.txt`   |
| `AUTOINSTALL_CHROOT_HOOK`      | Command run from the repo root in `arch-chroot`, as the target user, with temporary passwordless sudo | `./setup.sh`    |
| `AUTOINSTALL_FIRST_LOGIN_HOOK` | Command run once as the user at first login on the installed system. Empty means none | (empty)         |

What runs in each phase for this repo:

- **Installer**: base system, locales/timezone, console keymap, user creation.
- **pacstrap**: the official-repo packages from `install.txt`.
- **Chroot hook** (`./setup.sh`): runs all steps in chroot mode, including
  yay and the AUR packages, enabling services, groups, flatpak, the PAM
  keyring setup, the X11 keymap and stow.
- **First-login hook**: none.

Environment set by the installer for hooks:

- `AUTOINSTALL=1`
- `AUTOINSTALL_PHASE=chroot` or `first-login`
- `AUTOINSTALL_USER`: target user name
- `AUTOINSTALL_HOSTNAME`: target hostname

`setup.sh` enters chroot mode when `AUTOINSTALL_PHASE=chroot` or
`systemd-detect-virt --chroot` succeeds, and non-interactive mode when
`AUTOINSTALL=1` or in chroot mode. In non-interactive mode pacman, makepkg and
yay never prompt.

Constraints for hooks:

- Non-interactive: no prompts of any kind.
- Idempotent: safe to run again.
- No running services: no `systemctl --now`, no `systemctl --user`, no
  gsettings or anything else that needs a live systemd or user session.

## TODO

- vim: pick and configure a colorscheme that matches the theme (Catppuccin Mocha)
- Claude Code: generate a new token (`claude setup-token`), store it in the keyring (`secret-tool store --label="Claude Code OAuth token" service claude-code key oauth_token`) and revoke the old one; clean copies in `~/.bash_history` and `~/.viminfo`
