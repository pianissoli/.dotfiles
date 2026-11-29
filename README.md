# .dotfiles

Arch Linux + i3 (startx no TTY1), py3status, rofi, picom, dunst, alacritty.

## Setup em uma máquina nova

1. Instalar o yay (AUR helper):

   ```sh
   sudo pacman -S --needed git base-devel
   git clone https://aur.archlinux.org/yay-bin.git /tmp/yay-bin
   cd /tmp/yay-bin && makepkg -si
   ```

2. Instalar os pacotes:

   ```sh
   yay -S --needed - < install.txt
   ```

3. Criar os links na home (mova antes qualquer arquivo que conflite):

   ```sh
   cd packages/ && stow * --dotfiles -t ~
   ```

4. Segredos e ajustes locais vão em `~/.bashrc.local` (fora do git).

TODO: add fzf script for choosing what to stow
