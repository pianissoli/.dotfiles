#!/usr/bin/env bash
# System setup from this repository (Arch Linux).
#
# Usage:
#   ./setup.sh            # run all steps, in order
#   ./setup.sh stow       # run only the chosen steps
#   ./setup.sh --list     # list the steps
#
# Run as your normal user (not root): the script calls sudo when needed.
# Every step can be repeated without side effects.
#
# Unattended mode (arch-autoinstall, see autoinstall.conf):
#   - chroot mode: AUTOINSTALL_PHASE=chroot, or `systemd-detect-virt --chroot`
#     succeeds. systemd is not running, so units are only enabled, not started.
#   - non-interactive mode: AUTOINSTALL=1, or chroot mode. No prompts at all.

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES_DIR="$DOTFILES/packages"
LOCALES=("en_US.UTF-8 UTF-8" "pt_BR.UTF-8 UTF-8")
SERVICES=(NetworkManager bluetooth docker)
KEYMAP_LAYOUT="br"
KEYMAP_VARIANT="abnt2"
STEPS=(locale keymap yay packages services groups flatpak keyring stow)

CHROOT=0
if [[ ${AUTOINSTALL_PHASE:-} == chroot ]] || systemd-detect-virt --chroot >/dev/null 2>&1; then
    CHROOT=1
fi
NONINTERACTIVE=0
if [[ ${AUTOINSTALL:-} == 1 ]] || (( CHROOT )); then
    NONINTERACTIVE=1
fi

# Extra flags that keep package managers from prompting
PACMAN_FLAGS=() MAKEPKG_FLAGS=() YAY_FLAGS=()
if (( NONINTERACTIVE )); then
    PACMAN_FLAGS=(--noconfirm)
    MAKEPKG_FLAGS=(--noconfirm)
    YAY_FLAGS=(--noconfirm --answerclean None --answerdiff None --answeredit None --removemake)
fi

log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }

step_locale() {
    log "Locales: ${LOCALES[*]}"
    local changed=0
    for l in "${LOCALES[@]}"; do
        if ! grep -qx "$l *" /etc/locale.gen; then
            sudo sed -i "s/^#\s*${l//./\\.}/${l}/" /etc/locale.gen
            changed=1
        fi
    done
    if (( changed )) || ! locale -a | grep -qi '^en_US\.utf8$'; then
        sudo locale-gen
    else
        info "already generated"
    fi
}

step_keymap() {
    log "X11 keyboard layout: $KEYMAP_LAYOUT ($KEYMAP_VARIANT)"
    # Set system-wide instead of `setxkbmap` in .xinitrc: that setting is lost
    # when udev re-adds the input devices (e.g. a pacman udev-reload hook), and
    # X then falls back to "us".
    local conf=/etc/X11/xorg.conf.d/00-keyboard.conf tmp
    tmp=$(mktemp)
    cat > "$tmp" <<CONF
Section "InputClass"
        Identifier "system-keyboard"
        MatchIsKeyboard "on"
        Option "XkbLayout" "$KEYMAP_LAYOUT"
        Option "XkbVariant" "$KEYMAP_VARIANT"
EndSection
CONF
    if cmp -s "$tmp" "$conf" 2>/dev/null; then
        info "already configured"
    else
        sudo install -Dm644 "$tmp" "$conf"
        info "wrote $conf"
    fi
    rm -f "$tmp"
}

step_yay() {
    log "yay (AUR helper)"
    if command -v yay >/dev/null; then info "already installed"; return; fi
    sudo pacman -S --needed "${PACMAN_FLAGS[@]}" git base-devel
    local tmp; tmp=$(mktemp -d)
    git clone https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    (cd "$tmp/yay-bin" && makepkg -si "${MAKEPKG_FLAGS[@]}")
    rm -rf "$tmp"
}

step_packages() {
    log "Packages from install.txt"
    # gvim replaces vim: remove it first so the conflict does not block
    # exact name: `pacman -Qq vim` also matches gvim, which provides vim
    if [[ $(pacman -Qq vim 2>/dev/null) == vim ]] && grep -qx gvim "$DOTFILES/install.txt"; then
        sudo pacman -Rdd --noconfirm vim
    fi
    # strip comments and blank lines so yay only sees package names
    sed -E 's/#.*//; s/[[:space:]]+$//; /^[[:space:]]*$/d' "$DOTFILES/install.txt" |
        yay -S --needed "${YAY_FLAGS[@]}" -
}

step_services() {
    log "Services: ${SERVICES[*]}"
    local enable=(enable --now)
    # no running systemd in a chroot: enable only, do not start
    (( CHROOT )) && enable=(enable)
    for s in "${SERVICES[@]}"; do
        if systemctl list-unit-files "$s.service" >/dev/null 2>&1; then
            sudo systemctl "${enable[@]}" "$s.service"
        else
            info "$s.service not installed, skipping"
        fi
    done
}

step_groups() {
    log "User groups"
    local user="${AUTOINSTALL_USER:-${USER:-}}"
    [[ -n $user ]] || user=$(id -un)
    if getent group docker >/dev/null && ! id -nG "$user" | grep -qw docker; then
        sudo usermod -aG docker "$user"
        info "added $user to the docker group (takes effect after logout/login)"
    else
        info "nothing to do"
    fi
}

step_flatpak() {
    log "Flathub"
    if command -v flatpak >/dev/null; then
        sudo flatpak remote-add --if-not-exists flathub \
            https://dl.flathub.org/repo/flathub.flatpakrepo
    else
        info "flatpak not installed, skipping"
    fi
}

step_keyring() {
    log "gnome-keyring unlocked at login (PAM)"
    [[ -e /usr/lib/security/pam_gnome_keyring.so ]] || { info "gnome-keyring not installed"; return 1; }

    local pam=/etc/pam.d/login tmp
    if grep -q pam_gnome_keyring "$pam"; then
        info "PAM already configured"
    else
        tmp=$(mktemp)
        # auth: at the end of the auth section | session: at the end of the file (auto_start)
        sed '/^auth[[:space:]]\+include[[:space:]]\+system-local-login/a auth       optional     pam_gnome_keyring.so' "$pam" > "$tmp"
        echo 'session    optional     pam_gnome_keyring.so auto_start' >> "$tmp"
        # only apply if both lines were added and the rest of the file is intact
        if [[ $(grep -c pam_gnome_keyring "$tmp") -eq 2 ]] &&
           diff <(grep -v pam_gnome_keyring "$tmp") "$pam" >/dev/null; then
            sudo cp -a "$pam" "$pam.bak"
            sudo install -m 644 "$tmp" "$pam"
            info "PAM updated (original in $pam.bak)"
        else
            info "PAM edit did not validate; nothing was changed"; rm -f "$tmp"; return 1
        fi
        rm -f "$tmp"
    fi

    # changing the user's password also updates the keyring password
    if ! grep -q pam_gnome_keyring /etc/pam.d/passwd; then
        echo 'password   optional     pam_gnome_keyring.so' | sudo tee -a /etc/pam.d/passwd >/dev/null
        info "/etc/pam.d/passwd updated"
    fi

    if (( CHROOT )); then
        # no user session in a chroot: enable the socket for all users instead
        sudo systemctl --global enable gnome-keyring-daemon.socket 2>/dev/null || true
    else
        systemctl --user enable gnome-keyring-daemon.socket 2>/dev/null || true
    fi
    info "log out and back in on the TTY to create/unlock the keyring"
}

step_stow() {
    log "Home symlinks (stow)"
    command -v stow >/dev/null || { info "stow not installed"; return 1; }
    local backup="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
    local moved=0 pkg src rel target

    # Real files that would conflict go to the backup
    for pkg in "$PACKAGES_DIR"/*/; do
        while IFS= read -r -d '' src; do
            rel="${src#"$pkg"}"
            rel="$(sed -E 's#(^|/)dot-#\1.#g' <<<"$rel")"
            target="$HOME/$rel"
            # Skip whatever already points into the repo (direct link or a
            # folder "folded" by stow, e.g. ~/.config/i3 -> repo). Move the
            # rest, if it exists.
            [[ -e $target || -L $target ]] || continue
            [[ $(realpath -m "$target") == "$DOTFILES"/* ]] && continue
            mkdir -p "$backup/$(dirname "$rel")"
            mv "$target" "$backup/$rel"
            info "backup: ~/$rel"
            moved=1
        done < <(find "$pkg" -type f ! -path '*/__pycache__/*' -print0)
    done
    (( moved )) && info "old files in $backup"

    cd "$PACKAGES_DIR"
    stow --dotfiles -t "$HOME" -R */
    info "ok"
}

main() {
    [[ $EUID -eq 0 ]] && { echo "Do not run as root; use your normal user." >&2; exit 1; }
    if [[ ${1:-} == --list ]]; then printf '%s\n' "${STEPS[@]}"; exit; fi

    local steps=("$@")
    (( ${#steps[@]} )) || steps=("${STEPS[@]}")
    for s in "${steps[@]}"; do
        declare -F "step_$s" >/dev/null || { echo "unknown step: $s (see --list)" >&2; exit 1; }
    done
    for s in "${steps[@]}"; do "step_$s"; done

    log "Done. Secrets and local settings go in ~/.bashrc.local (not in git)."
}

main "$@"
