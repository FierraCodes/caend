# Login screen

caend has its own login screen: a [greetd](https://sr.ht/~kennylevinsen/greetd/) greeter written in
Quickshell. It reuses the lock screen (clock, profile picture, the shape-masked password field and its
messages) with your colours, wallpaper and shell settings, so logging in looks like unlocking.

## Setup

Install greetd, then run the installer from your own account (it needs your username):

```sh
sudo pacman -S greetd
sudo caend-greeter install          # add --face for Howdy face login, see below
sudo systemctl disable display-manager.service   # only if another login manager (SDDM, GDM...) is enabled
sudo systemctl enable greetd.service
```

Reboot. If your shell profile starts uwsm or Hyprland on tty1, remove that first so it doesn't race greetd.

The installer:

- points `/etc/greetd/config.toml` at `caend-greeter` (the old file is kept as `config.toml.bak`),
- adds `pam_gnome_keyring` to `/etc/pam.d/greetd` so the keyring unlocks at login (backup in `greetd.bak`),
- creates `/var/lib/caend-greeter`, where your theme is copied for the greeter (readable only by you and the
  `greeter` user),
- copies the greeter's compositor config to `/etc/caend-greeter/`.

## Try it first

You can try the real login screen on a spare TTY without enabling anything. Log out first (a second session
of the same user fights the first one over its user services), then from a TTY:

```sh
printf '[terminal]\nvt = 5\n[default_session]\ncommand = "caend-greeter"\nuser = "greeter"\n' > /tmp/greetd-test.toml
sudo greetd --config /tmp/greetd-test.toml
```

## How it works

greetd runs `caend-greeter` as its `greeter` user. That starts a bare Hyprland (or niri, if Hyprland isn't
installed) with no keybinds, which runs `qs -p <shell>/greeter.qml`. Once you log in, the greeter quits,
the compositor stops, and greetd starts the session you picked.

While you are logged in, the shell runs `caend-greeter sync` whenever your scheme, wallpaper, `shell.json`
or `~/.face` change, so the next login screen matches. Run it by hand if the shell isn't running.

On the login screen:

- Type your password and press **Enter** to log in. With face login on, **Enter** on an empty password
  scans your face instead.
- Pick an account from the user chips (shown when there's more than one). The session button cycles
  through `/usr/share/wayland-sessions` (a uwsm Hyprland session is picked first).
- The last user and session are remembered.
- The power buttons need a login first: click restart or shut down (it stays highlighted, click again to
  cancel), then log in with your password or face, and it runs instead of the session.

## Face login (optional)

With [Howdy](https://github.com/boltgolt/howdy) set up (`sudo howdy add`), `sudo caend-greeter install --face`
adds `auth sufficient pam_howdy.so` to the top of `/etc/pam.d/greetd`, behind a `pam_exec` check so it only
runs when you ask for it: press **Enter** on an empty password to scan, or just type your password (no scan).
Already set up face login with an older version? Run `sudo caend-greeter install --face` again to add the check. A face login can't unlock the GNOME keyring
(it needs your password), so apps may ask for the keyring password once.

## Keyboard layout and monitors

The greeter's compositor uses its own config: `/etc/caend-greeter/hyprland.lua` (or `niri.kdl`). Set your
keyboard layout there, or your password is typed in US layout:

```lua
hl.config({ input = { kb_layout = "de" } })
```

Every monitor runs at scale 1. On Hyprland the other monitors mirror the first one, so the login screen and
the cursor are the same on all of them. niri can't mirror, so it shows the login card on each monitor instead.

## Troubleshooting

- The greeter's log is `/var/cache/caend-greeter/greeter.log` (`greeter.log.old` is the run before).
- It needs the installed shell (`sudo cmake --install build`), not a dev build in your home folder, since
  the `greeter` user can't read your home.
- From a TTY (Ctrl+Alt+F2), `sudo systemctl disable greetd` and a reboot bring back your old login.
- greetd fails at boot with `PAM unable to dlopen(...)` and `start-limit-hit`: a module in greetd's PAM stack
  is missing or can't load its library (e.g. `pam_p11.so` needing `libp11.so.3` after a partial update).
  `sudo caend-greeter install` checks for this and names the module; reinstall the package that owns it
  (`pacman -Qo /usr/lib/security/<module>`) or remove its line from the PAM file.
