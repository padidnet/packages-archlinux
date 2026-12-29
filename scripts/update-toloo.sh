#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pkgbuild="$repo_root/packages/toloo-bin/PKGBUILD"
tag="${1:-}"

if [[ -z "$tag" ]]; then
  echo "usage: $0 <release-tag>" >&2
  exit 1
fi

if [[ ! "$tag" =~ ^v[0-9]+(\.[0-9]+)+(-[0-9A-Za-z.]+)?$ ]]; then
  echo "error: expected a release tag like v0.2.0 or v0.2.0-rc.1, got: $tag" >&2
  exit 1
fi

version="${tag#v}"
version="${version//-/_}"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

asset_name="toloo-${tag}-linux-x86_64.tar.gz"
asset_url="https://github.com/padidnet/toloo/releases/download/${tag}/${asset_name}"
license_url="https://raw.githubusercontent.com/padidnet/toloo/${tag}/LICENSE"

fetch() {
  local url="$1"
  local output="$2"
  local attempt
  for attempt in $(seq 1 20); do
    if curl -fsSL --connect-timeout 15 --max-time 300 "$url" -o "$output"; then
      return 0
    fi
    if (( attempt < 20 )); then
      echo "Download failed for $url (attempt $attempt/20); retrying in 3s..." >&2
      sleep 3
    fi
  done
  echo "error: failed to download $url" >&2
  return 1
}

fetch "$asset_url" "$tmp_dir/$asset_name"
fetch "$license_url" "$tmp_dir/LICENSE"

asset_sha="$(sha256sum "$tmp_dir/$asset_name" | awk '{print $1}')"
license_sha="$(sha256sum "$tmp_dir/LICENSE" | awk '{print $1}')"

python3 - "$pkgbuild" "$version" "$asset_sha" "$license_sha" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
version, asset_sha, license_sha = sys.argv[2:5]
text = path.read_text()

updated, count = re.subn(r"(?m)^pkgver=.*$", f"pkgver={version}", text, count=1)
if count != 1:
    raise SystemExit("error: PKGBUILD has no pkgver= line")

updated, count = re.subn(r"(?m)^pkgrel=.*$", "pkgrel=1", updated, count=1)
if count != 1:
    raise SystemExit("error: PKGBUILD has no pkgrel= line")

sums_match = re.search(r"(?ms)^sha256sums=\(\n.*?^\)", updated)
if not sums_match:
    raise SystemExit("error: PKGBUILD has no multiline sha256sums array")

sum_lines = [line for line in sums_match.group(0).splitlines()[1:-1] if line.strip()]
if len(sum_lines) != 3:
    raise SystemExit(f"error: expected 3 checksum entries, found {len(sum_lines)}")

desktop_match = re.search(r"'([0-9a-f]{64})'", sum_lines[2])
if not desktop_match:
    raise SystemExit("error: could not preserve toloo.desktop checksum")

replacement = "\n".join(
    [
        "sha256sums=(",
        f"  '{asset_sha}'",
        f"  '{license_sha}'",
        f"  '{desktop_match.group(1)}'",
        ")",
    ]
)
updated = updated[: sums_match.start()] + replacement + updated[sums_match.end() :]

if updated == text:
    print("PKGBUILD is already up to date")
else:
    path.write_text(updated)
    print(f"Updated {path.name} to {version}")
PY
