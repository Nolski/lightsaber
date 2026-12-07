#!/usr/bin/env bash
# One command to turn a fresh Fedora KDE install into the working machine.
#
#   curl -fsSL https://raw.githubusercontent.com/Nolski/lightsaber/master/bootstrap.sh | bash
#
# Before running it:
#   - install Fedora KDE with the same username and login password as before
#     (the password unlocks the restored KDE Wallet)
#   - open 1Password on the web and copy the backup bundle
#
# It asks for two things, the bundle and your login password, then:
#   1. installs restic, git and Ansible
#   2. writes the backup credentials from the bundle
#   3. restores your SSH keys, private settings and this repository
#   4. runs the playbook, which installs everything and restores the rest
set -euo pipefail

REPO_HTTPS="https://github.com/Nolski/lightsaber.git"
REPO_SSH="git@github.com:Nolski/lightsaber.git"
REPO_DIR="$HOME/code/lightsaber"
RESTORE_HOST="${LIGHTSABER_HOST:-sickle}"

say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# A yellow lightsaber powering on. Skipped when the output is not a terminal
# that can draw it (pipes, the bare Linux console, NO_COLOR).
ignite() {
  [ -t 1 ] || return 0
  case "${TERM:-dumb}" in dumb|linux) return 0 ;; esac
  [ -z "${NO_COLOR:-}" ] || return 0
  local yellow=$'\033[1;38;5;226m' hot=$'\033[1;38;5;230m' amber=$'\033[38;5;214m'
  local steel=$'\033[38;5;245m' off=$'\033[0m'
  local hilt='▐▓▒▣▒▓▓▌' blade='' cols max i colour
  cols=$(tput cols 2>/dev/null || echo 80)
  max=$(( cols - 18 ))
  [ "$max" -gt 48 ] && max=48
  [ "$max" -ge 12 ] || return 0
  printf '\033[?25l\n'
  # the blade extends, with a fading tip leading it
  for (( i = 0; i < max; i += 2 )); do
    blade+='██'
    printf '\r  %s%s%s%s%s▓▒░%s\033[K' "$steel" "$hilt" "$yellow" "$blade" "$amber" "$off"
    sleep 0.03
  done
  # it flares white-hot for a moment, then settles
  for colour in "$hot" "$yellow" "$hot" "$yellow"; do
    printf '\r  %s%s%s%s▌%s\033[K' "$steel" "$hilt" "$colour" "$blade" "$off"
    sleep 0.07
  done
  printf '\n\n  %sL I G H T S A B E R%s\n' "$yellow" "$off"
  printf '\033[?25h'
}

# `bootstrap.sh --ignite` only plays the animation, to see what it looks like.
if [ "${1:-}" = "--ignite" ]; then
  ignite
  exit 0
fi

[ "$(id -u)" -ne 0 ] || die "run this as your normal user, not root"
grep -q '^ID=fedora' /etc/os-release || die "this script expects Fedora"

# When the script arrives through a pipe, stdin is the script itself, so
# questions are asked on the terminal directly.
exec 3</dev/tty || die "no terminal to ask questions on"

pwfile=""
keepalive_pid=""
cleanup() {
  [ -t 1 ] && printf '\033[?25h'   # make sure the cursor is visible again
  [ -n "$keepalive_pid" ] && kill "$keepalive_pid" 2>/dev/null || true
  [ -n "$pwfile" ] && rm -f "$pwfile"
}
trap cleanup EXIT

ignite

# --- 1. the two things only you can supply --------------------------------
say "Backup bundle"
printf 'Paste the bundle from 1Password and press Enter (it will not be shown): ' >&2
IFS= read -r -s -u 3 bundle; echo >&2
decoded=$(printf '%s' "$bundle" | tr -d '[:space:]' | base64 -d 2>/dev/null) || die "that did not decode; copy the whole bundle"
unset bundle
RESTIC_REPOSITORY="" AWS_ACCESS_KEY_ID="" AWS_SECRET_ACCESS_KEY="" RESTIC_PASSWORD=""
while IFS= read -r line; do
  key="${line%%=*}"; value="${line#*=}"
  case "$key" in
    RESTIC_REPOSITORY) RESTIC_REPOSITORY="$value" ;;
    AWS_ACCESS_KEY_ID) AWS_ACCESS_KEY_ID="$value" ;;
    AWS_SECRET_ACCESS_KEY) AWS_SECRET_ACCESS_KEY="$value" ;;
    RESTIC_PASSWORD) RESTIC_PASSWORD="$value" ;;
  esac
done <<<"$decoded"
unset decoded
[ -n "$RESTIC_REPOSITORY" ] && [ -n "$AWS_ACCESS_KEY_ID" ] && [ -n "$AWS_SECRET_ACCESS_KEY" ] && [ -n "$RESTIC_PASSWORD" ] \
  || die "the bundle is missing a value; make a new one with restic-bundle-to-clipboard"

say "Login password"
printf 'Your login password, for sudo (it will not be shown): ' >&2
IFS= read -r -s -u 3 sudo_password; echo >&2
printf '%s\n' "$sudo_password" | sudo -S -p '' -v 2>/dev/null || die "sudo did not accept that password"
( while true; do sudo -n true 2>/dev/null || exit; sleep 50; done ) &
keepalive_pid=$!

# --- 2. tools --------------------------------------------------------------
say "Installing restic, git and Ansible"
sudo dnf install -y restic git ansible python3-libdnf5

# --- 3. backup credentials ---------------------------------------------------
say "Writing backup credentials"
umask 077
mkdir -p "$HOME/.config/restic"
printf '%s' "$RESTIC_PASSWORD" > "$HOME/.config/restic/password"
cat > "$HOME/.config/restic/b2.env" <<EOF
# Backblaze B2 credentials for restic (S3-compatible API). Keep this file mode 600.
AWS_ACCESS_KEY_ID=$AWS_ACCESS_KEY_ID
AWS_SECRET_ACCESS_KEY=$AWS_SECRET_ACCESS_KEY
RESTIC_REPOSITORY=$RESTIC_REPOSITORY
RESTIC_PASSWORD_FILE=$HOME/.config/restic/password
EOF
umask 022
export RESTIC_REPOSITORY AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
export RESTIC_PASSWORD_FILE="$HOME/.config/restic/password"
unset RESTIC_PASSWORD

say "Checking the backup"
restic snapshots --host "$RESTORE_HOST" --path "$HOME" --latest 1 \
  || die "could not read the backup; check the bundle and that the username matches the old one"

# --- 4. the few things needed before the playbook can run --------------------
say "Restoring SSH keys, private settings and the lightsaber repository"
restic restore latest --host "$RESTORE_HOST" --path "$HOME" --target / \
  --include "$HOME/.ssh" \
  --include "$HOME/.config/lightsaber" \
  --include "$HOME/system-snapshot" \
  --include "$HOME/code/lightsaber"
if [ -d "$HOME/.ssh" ]; then
  chmod 700 "$HOME/.ssh"
  find "$HOME/.ssh" -type f ! -name '*.pub' -exec chmod 600 {} +
fi

if [ -f "$REPO_DIR/playbooks/fedora-workstation.yml" ]; then
  echo "Using the copy of lightsaber from the backup: $REPO_DIR"
else
  echo "lightsaber was not in the backup; cloning it"
  mkdir -p "$(dirname "$REPO_DIR")"
  git clone "$REPO_HTTPS" "$REPO_DIR" \
    || GIT_SSH_COMMAND='ssh -o StrictHostKeyChecking=accept-new' git clone "$REPO_SSH" "$REPO_DIR" \
    || die "could not get the lightsaber repository"
fi

# --- 5. everything else -------------------------------------------------------
say "Running the playbook (installs software, then restores your data)"
pwfile=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/lightsaber.XXXXXX")
chmod 600 "$pwfile"
printf '%s\n' "$sudo_password" > "$pwfile"
unset sudo_password
cd "$REPO_DIR"
ANSIBLE_FORCE_COLOR=1 ansible-playbook playbooks/fedora-workstation.yml \
  -e lightsaber_restore=true --become-password-file "$pwfile"

say "Done"
cat <<'EOF'
Reboot now. Your desktop settings are applied during the next start-up,
before the login screen.

Still to do by hand after the reboot:
  - unlock the 1Password browser extension
  - run `tailscale status`; if it is signed out, run `tailscale up`
  - re-pair anything that needs your phone (WhatsApp)
  - check that your browser logins survived; sign in again where they did not
EOF
printf 'Reboot now? [y/N] ' >&2
IFS= read -r -u 3 answer || answer=""
case "$answer" in y|Y|yes) sudo systemctl reboot ;; esac
