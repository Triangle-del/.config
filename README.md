# Dotfiles

Extremely minimal setup with customized suckless sources.
Built for dwm + Linux Mint.

## Layout

- `home/` contains selected home-directory configuration files.
- `home/.scid4.7/config/options.dat` contains SCID preferences; machine-specific
  engine paths and SCID history/data are excluded.
- `config/` contains selected files from `~/.config/`, preserving their
  relative paths.
- `config/yazi/` contains file-manager preferences, key bindings, and plugin
  dependency declarations.
- `config/Thunar/` contains custom actions and file-manager shortcuts.
- `config/mimeapps.list` contains default application associations.
- `config/xfce4/` contains portable keyboard, appearance, notification, and
  power settings; display, panel, and wallpaper state are excluded.
- `suckless/` contains the dmenu, dwm, and st source trees with the local
  `config.h` files.

The suckless source trees are copied without their Git metadata. Generated
build products, browser bookmarks, credentials, and runtime state are not
included.
`dwm-status` now lives in `~/.config/scripts/` and is started from
`~/.xprofile`.

To rebuild a suckless program, run `sudo make clean install` from its
directory. Build artifacts are ignored.

Run `~/.config/scripts/update-dotfiles.sh` after changing the selected configs
or suckless sources to refresh this snapshot. The updater is also copied into
`config/scripts/`. Review changes with `git status`; pass `-a` to generate a
Conventional Commit subject, commit, and push the snapshot.

## LAN remote access

The scripts in `config/scripts/` support Wake-on-LAN and SSH over a directly
connected private LAN. Copy `config/remote-access.conf.example` to
`~/.config/remote-access.conf` and set the target MAC, `.local` hostname, SSH
user, LAN broadcast address, and NetworkManager connection name; protect the
file with `chmod 600`. Keep machine-specific values out of Git.
Copy that private config to the always-on LAN computer along with
`wake-laptop-and-ssh.sh`; the laptop cannot run its own wake script while
suspended.

Use `suspend-laptop-via-ssh.sh` to set Wi-Fi magic-packet wake and suspend the
laptop. `disable-remote-access.sh` reverses the SSH, Wi-Fi wake, and lid
inhibitor setup locally. To enable SSH, run `ssh-server-on.sh` locally; it
allows TCP/22 only from the current private subnet. After installing the
dotfiles, enable the lid-close behavior with
`systemctl --user enable --now closed-lid-ssh-inhibit.service`.

## Notes
