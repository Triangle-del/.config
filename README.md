# Dotfiles

Extremely minimal setup with customized suckless sources.
Built for dwm + Linux Mint.

## Layout

- `home/` contains selected home-directory configuration files.
- `config/` contains selected files from `~/.config/`, preserving their
  relative paths.
- `config/xfce4/` contains portable keyboard, appearance, notification, and
  power settings; display, panel, and wallpaper state are excluded.
- `suckless/` contains the dmenu, dwm, and st source trees with the local
  `config.h` files.

The suckless source trees are copied without their Git metadata. Generated
build products, browser bookmarks, and runtime state are not included.
`dwm-status` now lives in `~/.config/scripts/` and is started from
`~/.xprofile`.

To rebuild a suckless program, run `sudo make clean install` from its
directory. Build artifacts are ignored.

Run `~/.config/scripts/update-dotfiles.sh` after changing the selected configs
or suckless sources to refresh this snapshot. The updater stays in `~/.config`
and is not copied into this repository. Review the result with `git status`;
the script does not stage or commit changes.

## Notes
