#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/scripts/add-repo.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

expected_url='Server = https://padidnet.github.io/packages-archlinux/$arch'

# Missing section: appends one complete block.
conf="$tmp/missing.conf"
printf '[options]\nColor\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n' > "$conf"
PACMAN_CONF="$conf" bash "$script" >/dev/null
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "missing section was not appended once"
grep -Fxq "$expected_url" "$conf" || fail "server URL was not appended"
grep -Fxq 'SigLevel = Required' "$conf" || fail "SigLevel was not appended"

# Second run: idempotent, no duplicate section.
before="$(sha256sum "$conf")"
PACMAN_CONF="$conf" bash "$script" >/dev/null
after="$(sha256sum "$conf")"
[[ "$before" == "$after" ]] || fail "second run modified pacman.conf"
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "second run added a duplicate section"

# Commented-out example only: adds one active block.
conf="$tmp/commented.conf"
printf '[options]\nColor\n\n#[padidnet]\n#SigLevel = Required\n#Server = https://example.invalid/$arch\n' > "$conf"
PACMAN_CONF="$conf" bash "$script" >/dev/null
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "commented section was treated as active"
grep -Fxq "$expected_url" "$conf" || fail "server URL missing after commented section"
PACMAN_CONF="$conf" bash "$script" >/dev/null
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "idempotence failed after a commented section"

# Active section with Server: left unchanged.
conf="$tmp/active.conf"
printf '[options]\nColor\n\n[padidnet]\nSigLevel = Required\nServer = https://mirror.example/$arch\n' > "$conf"
before="$(sha256sum "$conf")"
PACMAN_CONF="$conf" bash "$script" >/dev/null
after="$(sha256sum "$conf")"
[[ "$before" == "$after" ]] || fail "active section was modified"
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "active section was duplicated"

# Active section using Include: left unchanged.
conf="$tmp/include.conf"
printf '[options]\nColor\n\n[padidnet]\nSigLevel = Required\nInclude = /etc/pacman.d/padidnet-mirrors\n' > "$conf"
before="$(sha256sum "$conf")"
PACMAN_CONF="$conf" bash "$script" >/dev/null
after="$(sha256sum "$conf")"
[[ "$before" == "$after" ]] || fail "active Include section was modified"

# Active section without a server: ignored with a warning, not modified.
conf="$tmp/incomplete.conf"
printf '[options]\nColor\n\n[padidnet]\n#Server = https://example.invalid/$arch\n\n[community]\n' > "$conf"
before="$(sha256sum "$conf")"
if ! PACMAN_CONF="$conf" bash "$script" >/dev/null 2>"$tmp/incomplete.err"; then
  fail "incomplete active section should still be ignored"
fi
after="$(sha256sum "$conf")"
[[ "$before" == "$after" ]] || fail "incomplete section was modified"
grep -Fq 'warning: that section has no active Server or Include entry.' "$tmp/incomplete.err" || fail "warning missing for incomplete section"

# Missing trailing newline: appends cleanly.
conf="$tmp/no-newline.conf"
printf '[options]\nColor' > "$conf"
PACMAN_CONF="$conf" bash "$script" >/dev/null
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "block missing after no-newline file"
grep -Fxq "$expected_url" "$conf" || fail "server URL missing after no-newline file"
PACMAN_CONF="$conf" bash "$script" >/dev/null
[[ "$(grep -c '^\[padidnet\]$' "$conf")" -eq 1 ]] || fail "idempotence failed after no-newline file"

echo "All add-repo.sh tests passed."
