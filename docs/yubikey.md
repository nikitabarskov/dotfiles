# YubiKey for sudo, login, screen lock, and 1Password (Fedora)

A YubiKey touch plus its FIDO2 PIN replaces the password for `sudo`, the console
login, the `i3lock` screen lock, and every polkit prompt. 1Password unlock and
its SSH key approvals use polkit, so they work the same way.

Nothing here is managed by `install.sh`. The files live in `/etc/`, so repeat
the steps below on a new machine.

## How it works

PAM (the Linux login framework) runs a stack of modules for each service. The
module `pam_u2f` asks the YubiKey for a FIDO2 signature. The key signs only
after you touch it and enter the PIN. PAM checks the signature against the
public key stored in `/etc/u2f_mappings`. The module is marked `sufficient`, so
success ends the stack. If the key is absent or the check fails, PAM falls
through to fingerprint and password.

```
sudo, login, polkit-1 ──> yubikey-sufficient ──> pam_u2f (touch + PIN)
                      └─> system-auth          ──> fingerprint, password
```

`polkit-1` is the service name polkit uses. 1Password asks polkit to
authenticate you, so it follows this stack.

## Current configuration

| File                            | Purpose                                                                   |
| ------------------------------- | ------------------------------------------------------------------------- |
| `/etc/pam.d/yubikey-sufficient` | The `pam_u2f` line, shared by every service below                         |
| `/etc/pam.d/sudo`               | First line: `auth include yubikey-sufficient`                             |
| `/etc/pam.d/login`              | First line: `auth include yubikey-sufficient`. `i3lock` includes `login`. |
| `/etc/pam.d/polkit-1`           | First line: `auth include yubikey-sufficient`. Covers 1Password.          |
| `/etc/u2f_mappings`             | Root-owned map of user to enrolled keys (public keys and key handles)     |

Files in `/etc/pam.d/` override the packaged ones in `/usr/lib/pam.d/`, so
package updates do not replace them. The shared snippet is:

```pam
auth       sufficient     pam_u2f.so authfile=/etc/u2f_mappings origin=pam://nikita.workstation cue pinverification=1
```

- `authfile=/etc/u2f_mappings` is a central file owned by root, so code running
  as your user cannot swap in a key it controls.
- `origin=pam://<hostname>` must equal the value used at enrollment. If it
  differs, authentication fails. The hostname is pinned, so renaming the machine
  does not break the keys. Changing the origin means re-enrolling.
- `cue` prints a "touch your key" message.
- `pinverification=1` requires the FIDO2 PIN, so a stolen key alone is not
  enough.

`/etc/pam.d/polkit-1` is the full file:

```pam
#%PAM-1.0

auth       include      yubikey-sufficient
auth       include      system-auth
account    include      system-auth
password   include      system-auth
session    include      system-auth
```

## Setup from scratch

1. Install the tools.

   ```sh
   sudo dnf install pam-u2f pamu2fcfg yubikey-manager
   ```

2. Set a FIDO2 PIN on each key. Use at least 8 characters. The key blocks after
   8 wrong attempts in a row, and a block needs a FIDO reset that erases all
   FIDO credentials on the key. To forbid short PINs later, run
   `ykman fido access set-min-length 8`.

   ```sh
   ykman fido access change-pin
   ```

3. Enroll the keys into the central file. Plug in one key at a time and touch it
   when it blinks. Use the same origin for every key.

   ```sh
   pamu2fcfg -u "$USER" -o "pam://$(hostname)" | sudo tee /etc/u2f_mappings    # first key
   pamu2fcfg -n -o "pam://$(hostname)" | sudo tee -a /etc/u2f_mappings         # each spare key
   sudo chown root:root /etc/u2f_mappings && sudo chmod 644 /etc/u2f_mappings
   sudo restorecon -v /etc/u2f_mappings
   ```

   `-n` omits the username so the spare key's credential joins the user's line.
   The output may land on a new line starting with `:`. If so, join it:

   ```sh
   sudo sed -i -e ':a;N;$!ba;s/\n:/:/g' /etc/u2f_mappings
   ```

   `sudo cat /etc/u2f_mappings` must show one line per user, as
   `user:key1:key2`. The file holds public keys and key handles, not secrets.
   Keep it out of git anyway.

4. Create the shared snippet. Replace the origin with your hostname.

   ```sh
   echo 'auth       sufficient     pam_u2f.so authfile=/etc/u2f_mappings origin=pam://'"$(hostname)"' cue pinverification=1' \
     | sudo tee /etc/pam.d/yubikey-sufficient
   ```

5. Add `auth include yubikey-sufficient` as the **first** `auth` line of
   `/etc/pam.d/sudo`, `/etc/pam.d/login`, and `/etc/pam.d/polkit-1`. If the file
   does not exist in `/etc/pam.d/`, copy it from `/usr/lib/pam.d/` first. Keep a
   root shell open while you test, so a mistake cannot lock you out.

6. Test in a second terminal. Test each key alone.

   ```sh
   sudo -k && sudo true     # touch the key, then enter the PIN
   pkexec true              # same stack, used by 1Password
   ```

   Lock and unlock with `i3lock`, and try a console login on a TTY.

## 1Password

1. Run a polkit agent. i3 starts none. This repo starts `lxpolkit` from
   `.config/i3/config`. Install it with `sudo dnf install lxpolkit`.
2. In 1Password, enable **Settings → Security → Unlock using system
   authentication service**, then **Settings → Developer → Use the SSH agent**.

If unlock fails within milliseconds, no polkit agent is running.

Keep the PINs of both keys in 1Password, and keep the master password and Secret
Key backed up elsewhere. Do not switch 1Password to a mode where only the key
unlocks it.

## Migration from pam_yubico (done 2026-12-19)

The setup used `pam_yubico` with HMAC challenge-response on slot 2. Yubico
retired that module on 2020-03-12 and recommends `pam-u2f`, so it was replaced.
The removal covered:

- The `pam_yubico` line in `/etc/pam.d/yubikey-sufficient`
- `/etc/pam.d/yubikey-required`, which no service used
- The `pam_yubico` package and `~/.yubico/`
- The HMAC secret in slot 2 (`ykman otp delete 2`)

Slot 1 still holds a credential unrelated to this setup. The migration also
closed the old weakness that `~/.yubico/` was writable by your own user.

## Known gaps

1. **Graphical login does not use the key.** `/etc/pam.d/lightdm.rpmsave` has an
   old customization. The package replaced the live file, and
   `/usr/lib/pam.d/lightdm` has no YubiKey line. Console login and `i3lock` do
   use the key. Fix it with an `/etc/pam.d/lightdm` that includes
   `yubikey-sufficient`.
2. **`su` and `sshd` are not covered.** This is intentional.
3. **`/etc/pam.d/lightdm.rpmsave` is stale.** It still names
   `yubikey-sufficient` but nothing reads it. It can be deleted.
4. **PIN and touch are one factor set.** A thief with the key needs your PIN,
   but knowing the PIN and holding the key gives root through `sudo`. Fall back
   to `required` plus the password if that is too weak.

## Recovery

- Key lost or broken: PAM falls through to fingerprint, then password. Nothing
  locks you out. Use the spare key, which is enrolled in `/etc/u2f_mappings`.
- Key blocked after 8 wrong PINs: reset the FIDO application with
  `ykman fido reset`, then re-enroll with `pamu2fcfg`. This erases all FIDO
  credentials on that key, including website passkeys.
- A bad PAM edit can lock you out of `sudo`. Keep a root shell open while you
  edit, or boot a live USB and revert the file.
- To disable the key everywhere, remove the `auth include yubikey-sufficient`
  line from the three files.

## References

- Yubico, pam-u2f overview, module arguments, and mapping files:
  <https://developers.yubico.com/pam-u2f/>
- Yubico, pam-u2f manuals (`pam_u2f`, `pamu2fcfg`):
  <https://developers.yubico.com/pam-u2f/Manuals/>
- Yubico, pam-u2f release notes:
  <https://developers.yubico.com/pam-u2f/Release_Notes.html>
- Yubico, end-of-life policy listing the retired PAM module:
  <https://www.yubico.com/support/terms-conditions/yubico-end-of-life-policy/>
- Yubico, YubiKey Manager CLI, FIDO commands (`ykman fido access`):
  <https://docs.yubico.com/software/yubikey/tools/ykman/FIDO_Commands.html>
- Yubico, YubiKey Manager CLI, OTP commands (`ykman otp delete`):
  <https://docs.yubico.com/software/yubikey/tools/ykman/OTP_Commands.html>
- Fedora Docs, Using YubiKeys with Fedora:
  <https://docs.fedoraproject.org/en-US/quick-docs/using-yubikeys/>
- Polkit manual:
  <https://www.freedesktop.org/software/polkit/docs/latest/polkit.8.html>
- Linux-PAM configuration file format (`pam.conf`):
  <https://man7.org/linux/man-pages/man5/pam.conf.5.html>
- 1Password, system authentication on Linux:
  <https://support.1password.com/system-authentication-linux/>
- 1Password, SSH agent: <https://developer.1password.com/docs/ssh/agent/>
