#!/usr/bin/env bash
set -euo pipefail

PACMAN_CONF="${PACMAN_CONF:-/etc/pacman.conf}"
REPO_NAME="padidnet"
REPO_URL='https://padidnet.github.io/packages-archlinux/$arch'

if [[ ! -f "$PACMAN_CONF" ]]; then
  echo "error: $PACMAN_CONF does not exist" >&2
  exit 1
fi

if [[ ! -w "$PACMAN_CONF" ]]; then
  echo "error: $PACMAN_CONF is not writable; run this script as root (for example with sudo)" >&2
  exit 1
fi

status="$(
  awk -v repo="$REPO_NAME" '
    function trim(s) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
      return s
    }
    {
      line = $0
      sub(/\r$/, "", line)
      stripped = line
      sub(/^[[:space:]]+/, "", stripped)
      if (stripped == "" || substr(stripped, 1, 1) == "#") {
        next
      }
      sub(/[[:space:]]*#.*$/, "", stripped)
      stripped = trim(stripped)
      if (substr(stripped, 1, 1) == "[") {
        if (stripped == "[" repo "]") {
          saw_repo = 1
          in_repo = 1
        } else {
          in_repo = 0
        }
        next
      }
      if (in_repo && stripped ~ /^(Server|Include)[[:space:]]*=/) {
        has_server = 1
      }
    }
    END {
      if (saw_repo && has_server) {
        print "active"
      } else if (saw_repo) {
        print "incomplete"
      } else {
        print "missing"
      }
    }
  ' "$PACMAN_CONF"
)"

case "$status" in
  active)
    echo "Paddi.net repository is already enabled in $PACMAN_CONF; leaving it unchanged."
    exit 0
    ;;
  incomplete)
    echo "error: $PACMAN_CONF already has an active [$REPO_NAME] section without an active Server or Include entry." >&2
    echo "Fix or remove that section before running this script again." >&2
    exit 1
    ;;
esac

if [[ -s "$PACMAN_CONF" ]] && [[ -n "$(tail -c 1 "$PACMAN_CONF")" ]]; then
  printf '\n' >> "$PACMAN_CONF"
fi

printf '\n[%s]\nSigLevel = Required\nServer = %s\n' "$REPO_NAME" "$REPO_URL" >> "$PACMAN_CONF"
echo "Added Paddi.net repository to $PACMAN_CONF."
