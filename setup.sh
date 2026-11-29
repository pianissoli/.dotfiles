#!/usr/bin/env bash
# Setup do sistema a partir deste repositório (Arch Linux).
#
# Uso:
#   ./setup.sh            # roda todas as etapas, na ordem
#   ./setup.sh stow       # roda só as etapas escolhidas
#   ./setup.sh --list     # lista as etapas
#
# Rode como seu usuário (não como root): o script chama sudo quando precisa.
# Todas as etapas podem ser repetidas sem efeito colateral.

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES_DIR="$DOTFILES/packages"
LOCALES=("en_US.UTF-8 UTF-8" "pt_BR.UTF-8 UTF-8")
SERVICES=(NetworkManager bluetooth docker)
STEPS=(locale yay packages services groups flatpak keyring stow)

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
        info "já gerados"
    fi
}

step_yay() {
    log "yay (AUR helper)"
    if command -v yay >/dev/null; then info "já instalado"; return; fi
    sudo pacman -S --needed --noconfirm git base-devel
    local tmp; tmp=$(mktemp -d)
    git clone https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm)
    rm -rf "$tmp"
}

step_packages() {
    log "Pacotes de install.txt"
    # gvim substitui o vim: remove antes para não travar no conflito
    if pacman -Qq vim >/dev/null 2>&1 && grep -qx gvim "$DOTFILES/install.txt"; then
        sudo pacman -Rdd --noconfirm vim
    fi
    yay -S --needed - < "$DOTFILES/install.txt"
}

step_services() {
    log "Serviços: ${SERVICES[*]}"
    for s in "${SERVICES[@]}"; do
        if systemctl list-unit-files "$s.service" >/dev/null 2>&1; then
            sudo systemctl enable --now "$s.service"
        else
            info "$s.service não instalado, pulando"
        fi
    done
}

step_groups() {
    log "Grupos do usuário"
    if getent group docker >/dev/null && ! id -nG "$USER" | grep -qw docker; then
        sudo usermod -aG docker "$USER"
        info "adicionado ao grupo docker (vale após logout/login)"
    else
        info "nada a fazer"
    fi
}

step_flatpak() {
    log "Flathub"
    if command -v flatpak >/dev/null; then
        sudo flatpak remote-add --if-not-exists flathub \
            https://dl.flathub.org/repo/flathub.flatpakrepo
    else
        info "flatpak não instalado, pulando"
    fi
}

step_keyring() {
    log "gnome-keyring destravado no login (PAM)"
    [[ -e /usr/lib/security/pam_gnome_keyring.so ]] || { info "gnome-keyring não instalado"; return 1; }

    local pam=/etc/pam.d/login tmp
    if grep -q pam_gnome_keyring "$pam"; then
        info "PAM já configurado"
    else
        tmp=$(mktemp)
        # auth: no fim da seção auth | session: no fim do arquivo (auto_start)
        sed '/^auth[[:space:]]\+include[[:space:]]\+system-local-login/a auth       optional     pam_gnome_keyring.so' "$pam" > "$tmp"
        echo 'session    optional     pam_gnome_keyring.so auto_start' >> "$tmp"
        # só aplica se as duas linhas entraram e o resto do arquivo ficou intacto
        if [[ $(grep -c pam_gnome_keyring "$tmp") -eq 2 ]] &&
           diff <(grep -v pam_gnome_keyring "$tmp") "$pam" >/dev/null; then
            sudo cp -a "$pam" "$pam.bak"
            sudo install -m 644 "$tmp" "$pam"
            info "PAM atualizado (original em $pam.bak)"
        else
            info "edição do PAM não validou; nada foi alterado"; rm -f "$tmp"; return 1
        fi
        rm -f "$tmp"
    fi

    # troca de senha do usuário também atualiza a senha do chaveiro
    if ! grep -q pam_gnome_keyring /etc/pam.d/passwd; then
        echo 'password   optional     pam_gnome_keyring.so' | sudo tee -a /etc/pam.d/passwd >/dev/null
        info "/etc/pam.d/passwd atualizado"
    fi

    systemctl --user enable gnome-keyring-daemon.socket 2>/dev/null || true
    info "faça logout e login no TTY para criar/destravar o chaveiro"
}

step_stow() {
    log "Links na home (stow)"
    command -v stow >/dev/null || { info "stow não instalado"; return 1; }
    local backup="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
    local moved=0 pkg src rel target

    # Arquivos reais que conflitariam vão para o backup
    for pkg in "$PACKAGES_DIR"/*/; do
        while IFS= read -r -d '' src; do
            rel="${src#"$pkg"}"
            rel="$(sed -E 's#(^|/)dot-#\1.#g' <<<"$rel")"
            target="$HOME/$rel"
            # Pula o que já aponta para o repo (link direto ou pasta "dobrada"
            # pelo stow, ex.: ~/.config/i3 -> repo). Move o resto que existir.
            [[ -e $target || -L $target ]] || continue
            [[ $(realpath -m "$target") == "$DOTFILES"/* ]] && continue
            mkdir -p "$backup/$(dirname "$rel")"
            mv "$target" "$backup/$rel"
            info "backup: ~/$rel"
            moved=1
        done < <(find "$pkg" -type f ! -path '*/__pycache__/*' -print0)
    done
    (( moved )) && info "arquivos antigos em $backup"

    cd "$PACKAGES_DIR"
    stow --dotfiles -t "$HOME" -R */
    info "ok"
}

main() {
    [[ $EUID -eq 0 ]] && { echo "Não rode como root; use seu usuário." >&2; exit 1; }
    if [[ ${1:-} == --list ]]; then printf '%s\n' "${STEPS[@]}"; exit; fi

    local steps=("$@")
    (( ${#steps[@]} )) || steps=("${STEPS[@]}")
    for s in "${steps[@]}"; do
        declare -F "step_$s" >/dev/null || { echo "etapa desconhecida: $s (veja --list)" >&2; exit 1; }
    done
    for s in "${steps[@]}"; do "step_$s"; done

    log "Pronto. Segredos e ajustes locais vão em ~/.bashrc.local (fora do git)."
}

main "$@"
