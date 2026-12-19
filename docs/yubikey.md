# YubiKey for sudo, login, screen lock, and 1Password (Fedora)

One YubiKey touch replaces the password for `sudo`, the console login, the
`i3lock` screen lock, and every polkit prompt. 1Password unlock and its SSH key
approvals use polkit, so they work with a touch too.

Nothing here is managed by `install.sh`. The files live in `/etc/pam.d/` and
`~/.yubico/`, so repeat the steps below on a new machine.

## How it works

PAM (the Linux login framework) runs a stack of modules for each service. The
module `pam_yubico` sends a random challenge to the YubiKey. The key answers
with an HMAC computed from a secret that never leaves the key. PAM compares the
answer with the one stored when you enrolled. The service then accepts the touch
and stops, because the module is marked `sufficient`. If the key is absent or
not touched, PAM falls through to fingerprint and password.

```
sudo, login, polkit-1 ──> yubikey-sufficient ──> pam_yubico (touch)
                      └─> system-auth          ──> fingerprint, password
```

`polkit-1` is the service name polkit uses. 1Password asks polkit to
authenticate you, so it follows this stack.

## Current configuration

| File                            | Purpose                                                                   |
| ------------------------------- | ------------------------------------------------------------------------- |
| `/etc/pam.d/yubikey-sufficient` | `auth sufficient pam_yubico.so mode=challenge-response`                   |
| `/etc/pam.d/yubikey-required`   | Same line with `required`. Not used anywhere.                             |
| `/etc/pam.d/sudo`               | First line: `auth include yubikey-sufficient`                             |
| `/etc/pam.d/login`              | First line: `auth include yubikey-sufficient`. `i3lock` includes `login`. |
| `/etc/pam.d/polkit-1`           | First line: `auth include yubikey-sufficient`. Covers 1Password.          |
| `~/.yubico/challenge-<serial>`  | One file per enrolled key (challenge and expected response)               |

Files in `/etc/pam.d/` override the packaged ones in `/usr/lib/pam.d/`, so
package updates do not replace them. `/etc/pam.d/polkit-1` is the full file:

```pam
#%PAM-1.0

auth       include      yubikey-sufficient
auth       include      system-auth
account    include      system-auth
password   include      system-auth
session    include      system-auth
```

## Setup from scratch

Assumption: this is the procedure that produces the state above. I reconstructed
the key-programming steps from the files on disk, and I did not record the
original commands. Check the slot and touch settings against the notes below.

1. Install the tools.

   ```sh
   sudo dnf install pam_yubico yubikey-manager
   ```

2. Program HMAC-SHA1 challenge-response on a slot. Slot 2 is the `pam_yubico`
   default. `--touch` makes the key wait for a physical touch. **This overwrites
   whatever is in that slot.** Check first with `ykman otp info`.

   ```sh
   ykman otp chalresp --generate --touch 2
   ```

3. Enroll the key for your user. This writes `~/.yubico/challenge-<serial>`.
   Repeat with each spare key plugged in.

   ```sh
   mkdir -p ~/.yubico
   ykpamcfg -2 -v
   ```

4. Create the two PAM snippets.

   ```sh
   echo 'auth       sufficient     pam_yubico.so mode=challenge-response' \
     | sudo tee /etc/pam.d/yubikey-sufficient
   echo 'auth       required     pam_yubico.so mode=challenge-response' \
     | sudo tee /etc/pam.d/yubikey-required
   ```

5. Add `auth include yubikey-sufficient` as the **first** `auth` line of
   `/etc/pam.d/sudo`, `/etc/pam.d/login`, and `/etc/pam.d/polkit-1`. If the file
   does not exist in `/etc/pam.d/`, copy it from `/usr/lib/pam.d/` first. Keep a
   root shell open while you test, so a mistake cannot lock you out.

6. Test in a second terminal.

   ```sh
   sudo -k && sudo true     # touch the key
   pkexec true              # same stack, used by 1Password
   ```

## 1Password

1. Run a polkit agent. i3 starts none. This repo starts `lxpolkit` from
   `.config/i3/config`. Install it with `sudo dnf install lxpolkit`.
2. In 1Password, enable **Settings → Security → Unlock using system
   authentication service**, then **Settings → Developer → Use the SSH agent**.

If unlock fails within milliseconds, no polkit agent is running.

## Review findings (2026-12-19)

These come from reading the live configuration. Nothing was changed.

1. **The PAM module is end-of-life.** Yubico retired `pam_yubico` on 2019-03-12
   (end-of-life 2020-03-12) and recommends `pam-u2f`. The Fedora package still
   builds, but it gets no fixes. The `ykpers` tools it relied on are also
   end-of-life, and `ykman` replaces them. Migrating to `pam-u2f` is the
   long-term fix.
2. **A touch is the only factor.** `sufficient` means a stolen key gives root
   through `sudo`, unlocks the screen, and logs in on a console. There is no PIN
   or password. If that is too weak, use `required` on top of the password:
   replace the `sufficient` include with `yubikey-required` in the three files.
3. **The challenge files are user-writable.** `~/.yubico/` belongs to you, and
   `pam_yubico` trusts what is in it. Code running as you can swap the files for
   ones matching a key it controls. The attacker still needs a physical key
   plugged in. The `pam_yubico` manual (`man pam_yubico`) describes the
   `chalresp_path` option, which points to a root-owned directory such as
   `/etc/yubico`. Using it closes this gap.
4. **Graphical login does not use the key.** `/etc/pam.d/lightdm.rpmsave` has
   the old customization with `yubikey-sufficient`. The package replaced the
   live file, and `/usr/lib/pam.d/lightdm` has no YubiKey line. Console login
   and the `i3lock` screen lock do use the key.
5. **A second key is enrolled.** `~/.yubico/` has challenge files for serials
   `32450325` and `32450334`. Only `32450334` was plugged in during the review.
   Confirm the other is a working spare you can find.
6. **`~/.yubico/authorized_yubikeys` is empty and unused.** It belongs to the
   OTP mode. Challenge-response mode ignores it.
7. **Covered services:** `sudo`, `sudo -i`, `login`, `i3lock`, polkit (`pkexec`,
   1Password). **Not covered:** `su`, `sshd`, `lightdm`.

## Recovery

- Key lost or broken: PAM falls through to fingerprint, then password. Nothing
  locks you out.
- A bad PAM edit can lock you out of `sudo`. Keep a root shell open while you
  edit, or boot a live USB and revert the file.
- To disable the key everywhere, remove the `auth include yubikey-sufficient`
  line from the three files.

## References

- Yubico, PAM module end-of-life notice (Yubico PAM module, 2019-03-12):
  <https://www.yubico.com/support/terms-conditions/yubico-end-of-life-policy/>
- Yubico PAM source, `pam_yubico` options (`chalresp_path`, `mode`):
  <https://github.com/Yubico/yubico-pam>
- Yubico, `pam-u2f` (the supported replacement):
  <https://developers.yubico.com/pam-u2f/>
- Yubico, YubiKey Manager CLI (`ykman otp chalresp`):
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
