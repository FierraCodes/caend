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
- gives the login screen its own PAM service, `/etc/pam.d/greetd-greeter`, which asks for no password and
  only lets the `greeter` user in, so a module that breaks later in your login stack can't keep it from starting,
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
Already set up face login with an older version? Run `sudo caend-greeter install --face` again to add the check.

### Unlock the keyring with your face

The GNOME keyring is encrypted with your password, so on its own a face login leaves it locked. To fix that,
seal your password into the TPM once and hook it in after Howdy:

```sh
sudo caend-keyring seal      # asks for your login password twice
sudo caend-keyring install   # needs systemd 255+, keyutils (keyctl) and face login set up as above
```

When Howdy accepts your face, PAM runs `caend-keyring unseal`, which decrypts the password with
`systemd-creds` and puts it in the login's kernel keyring for a moment. `pam_systemd_loadkey` hands it to
`pam_gnome_keyring` as if you'd typed it, and the key is dropped straight after. Typing your password works
as before. If unsealing fails, the face login still works and the keyring stays locked (apps ask once).

- The sealed password is in `/var/lib/caend-keyring/<user>.cred`, readable by root only, and only this
  machine's TPM can decrypt it, and only while PCR 7 (the Secure Boot state) is unchanged.
- **Seal again** (`sudo caend-keyring seal`) after you change your password, or after changing Secure Boot,
  its keys, or updating the firmware: the old one stops decrypting and the keyring just stays locked.
- PCR 7 only protects it with Secure Boot on (with it off, another OS booted on this PC could unseal it as
  root); `seal` warns you. It also makes a fooled face scan worth more, since it now opens the keyring too.
- It only hooks the login screen: the lock screen and admin prompts don't need it, because the keyring
  stays unlocked for the whole session once you've logged in.
- `sudo caend-keyring uninstall` takes it out of `/etc/pam.d/greetd` and deletes the sealed password.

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
- greetd fails at boot with `pam_setcred` errors and `start-limit-hit`, leaving tty1 on the boot messages: the
  login screen started through `/etc/pam.d/greetd`, where it has no password. A broken module there
  (`PAM unable to dlopen(...)`, e.g. `pam_p11.so` needing `libp11.so.3`) or the face/keyring jump lines (which
  end that password-less path on `pam_setcred: IGNORE`) stop it. Installs from before `greetd-greeter` existed
  hit this, so rerun `sudo caend-greeter install`, then
  `sudo systemctl reset-failed greetd && sudo systemctl restart greetd`. The installer also names any broken
  module; reinstall the package that owns it (`pacman -Qo /usr/lib/security/<module>`) or remove its line.
