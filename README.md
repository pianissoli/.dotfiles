# .dotfiles

Arch Linux + i3 (startx no TTY1), py3status, rofi, picom, dunst, alacritty.

## Setup em uma máquina nova

```sh
sudo pacman -S --needed git
git clone https://github.com/pianissoli/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles && ./setup.sh
```

O `setup.sh` roda como seu usuário (pede sudo quando precisa) e pode ser
repetido sem efeito colateral. Etapas, na ordem:

| Etapa      | O que faz                                                        |
|------------|------------------------------------------------------------------|
| `locale`   | Gera `en_US.UTF-8` e `pt_BR.UTF-8`                               |
| `yay`      | Instala o yay (AUR helper) se não existir                        |
| `packages` | Instala tudo de `install.txt` via yay                            |
| `services` | Habilita NetworkManager, bluetooth e docker                      |
| `groups`   | Adiciona o usuário ao grupo `docker`                             |
| `flatpak`  | Adiciona o repositório Flathub                                   |
| `keyring`  | Configura o PAM para destravar o gnome-keyring no login          |
| `stow`     | Cria os links na home; arquivos em conflito vão para `~/.dotfiles-backup/` |

Para rodar só algumas: `./setup.sh stow` ou `./setup.sh services groups`.
Lista: `./setup.sh --list`.

Segredos e ajustes locais vão em `~/.bashrc.local` (fora do git).

## TODO

- vim: escolher e configurar um colorscheme que combine com o tema (Catppuccin Mocha)
- Claude Code: gerar token novo (`claude setup-token`), guardar no keyring (`secret-tool store --label="Claude Code OAuth token" service claude-code key oauth_token`) e revogar o antigo; limpar cópias em `~/.bash_history` e `~/.viminfo`
