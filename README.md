![Lightsaber logo](https://github.com/nolski/lightsaber/blob/master/logo.png?raw=true)

[![License: BSD 3-Clause License](https://img.shields.io/badge/License-BSD%203--Clause-blue.svg)](https://opensource.org/licenses/BSD-3-Clause)

# Lightsaber

Lightsaber rebuilds my Fedora KDE laptop from a fresh install with one command.
It is a set of Ansible roles plus a bootstrap script, and it works together
with an encrypted [restic](https://restic.net) backup:

- **Lightsaber** installs software and puts configuration in place.
- **The backup** brings back data, private settings and secrets.

Nothing private is kept in this repository. It started as a fork of Justin
Flory's [Swiss Army Toolkit](https://gitlab.com/jwflory/swiss-army/).

## Rebuilding the machine

1. Install Fedora KDE. Use the same username and login password as before;
   the password unlocks the restored KDE Wallet, which browser logins depend on.
2. Open 1Password on the web and copy the backup bundle.
3. Run:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/Nolski/lightsaber/master/bootstrap.sh | bash
   ```

4. Paste the bundle and type your login password when asked.
5. Reboot when it finishes. Desktop settings are applied during that start-up.

Still done by hand afterwards: unlocking the 1Password extension, anything
that pairs with a phone, and any website that asks you to sign in again.

## Before wiping the old install

```bash
sickle-final-backup
```

This stops the browsers and the services listed in
`~/.config/lightsaber/stop-before-backup`, archives the system settings that
live outside the home directory, takes a final backup and verifies it. Do not
wipe unless it ends with `FINAL BACKUP OK`.

The backup bundle is made with `restic-bundle-to-clipboard`. It holds the
repository address, the storage key and the repository password as one line.

## What comes from where

| | Source |
|---|---|
| Packages, RPM Fusion, codecs, NVIDIA driver, flatpaks | `system/base`, `system/hardware`, `system/flatpak` |
| Firewall, automatic updates | `system/security` |
| Tailscale | `system/tailscale`; the device identity is restored from the system archive |
| Shell, git, tmux, vim and npm configuration | `apps/bash`, `apps/git`, `apps/tmux`, `apps/vim`, `apps/npm` |
| Language tools in the home directory | `apps/toolchains` |
| Claude Code | `apps/claude`; its settings and skills come from the backup |
| Nightly backup timer and helper commands | `apps/backup` |
| Projects, documents, vaults, app data, browser profiles, SSH keys | the backup, through `apps/restore` |
| KDE settings and the KDE Wallet | the backup, staged and applied at the next boot |
| Wi-Fi profiles | the system archive in `~/system-snapshot`, through `apps/restore` |
| Virtual environments and `node_modules` | recreated by `apps/rebuild` |

Shared settings are in `inventory/group_vars/workstation.yml`.

## Private settings

`~/.config/lightsaber/private.yml` is loaded when it exists. It lives only in
the backup and can set:

| Variable | Purpose |
|---|---|
| `restore_direct_paths_private` | extra hidden paths to restore |
| `restore_staged_paths_private` | extra paths to apply at the next boot |
| `restore_skip_paths_private` | top-level entries in the home directory to leave out |
| `secret_files_private` | files to make owner-only after the restore |
| `rebuild` | commands that recreate environments the backup leaves out |
| `tailscale_auth_key` | fallback if the restored Tailscale identity is rejected |

`~/.config/lightsaber/pip-user-requirements.txt`, when present, is reinstalled
with `pip install --user`.

## Running the playbook on its own

```bash
ansible-playbook playbooks/fedora-workstation.yml --ask-become-pass
ansible-playbook playbooks/fedora-workstation.yml --ask-become-pass --tags toolchains
```

The restore role does nothing unless `-e lightsaber_restore=true` is passed,
and it runs only once per install; it leaves a marker at
`~/.local/state/lightsaber/restored`.

### Interactive CLI

`scripts/lightsaber-cli.py` wraps the same commands in a menu. The base role
links it to `~/wkspc/bin/lightsaber`.

```bash
lightsaber                      # interactive menu
lightsaber --list-playbooks
lightsaber --list-tags playbooks/fedora-workstation.yml
lightsaber --playbook playbooks/fedora-workstation.yml --tags powerline,vim
lightsaber --playbook playbooks/fedora-workstation.yml --check
```

## License

BSD 3-Clause. See `LICENSE.txt`.
