#!/usr/bin/env bash
set -euo pipefail

repo_name="${REPO_NAME:-padidnet}"
arch="${ARCH:-x86_64}"
site_dir="${SITE_DIR:-site}"
packages_dir="${PACKAGES_DIR:-packages}"
fingerprint="${GPG_FINGERPRINT:?GPG_FINGERPRINT is required}"
build_commit="${BUILD_COMMIT:-}"
build_run_id="${BUILD_RUN_ID:-}"

if [[ ! "$arch" =~ ^[a-z0-9_]+$ ]]; then
  echo "error: invalid ARCH: $arch" >&2
  exit 1
fi

if [[ ! "$repo_name" =~ ^[a-z0-9][a-z0-9._-]*$ ]]; then
  echo "error: invalid REPO_NAME: $repo_name" >&2
  exit 1
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

fingerprint_file="$(tr -d '[:space:]' < key/fingerprint.txt)"
if [[ "$fingerprint_file" != "$fingerprint" ]]; then
  echo "error: key/fingerprint.txt does not match GPG_FINGERPRINT" >&2
  exit 1
fi

rm -rf -- "$site_dir"
install -d "$site_dir/$arch"

mapfile -t package_dirs < <(find "$packages_dir" -mindepth 2 -maxdepth 2 -name PKGBUILD -printf '%h\n' | sort)
if (( ${#package_dirs[@]} == 0 )); then
  echo "error: no packages found under $packages_dir" >&2
  exit 1
fi

for package_dir in "${package_dirs[@]}"; do
  echo "::group::Building $package_dir for $arch"
  pushd "$package_dir" >/dev/null

  rm -f -- ./*.pkg.tar.zst ./*.pkg.tar.zst.sig ./*.pkg.tar.xz ./*.pkg.tar.xz.sig
  makepkg --cleanbuild --clean --force --noconfirm --syncdeps --sign --key "$fingerprint"

  mapfile -t built_packages < <(find . -maxdepth 1 -type f -name '*.pkg.tar.*' ! -name '*.sig' -printf '%f\n' | sort)
  if (( ${#built_packages[@]} == 0 )); then
    echo "error: makepkg produced no packages in $package_dir" >&2
    exit 1
  fi

  for package_file in "${built_packages[@]}"; do
    if [[ ! -f "$package_file.sig" ]]; then
      echo "error: missing package signature for $package_file" >&2
      exit 1
    fi
    echo "Publishing $package_file"
    install -m 644 "$package_file" "$root/$site_dir/$arch/$package_file"
    install -m 644 "$package_file.sig" "$root/$site_dir/$arch/$package_file.sig"
  done

  popd >/dev/null
  echo "::endgroup::"
done

mapfile -t published_packages < <(find "$site_dir/$arch" -maxdepth 1 -type f -name '*.pkg.tar.*' ! -name '*.sig' -printf '%p\n' | sort)
if (( ${#published_packages[@]} == 0 )); then
  echo "error: no packages staged for $arch" >&2
  exit 1
fi

repo_db="$site_dir/$arch/$repo_name.db.tar.gz"
repo-add --noconfirm --sign --key "$fingerprint" "$repo_db" "${published_packages[@]}"

for extension in db files; do
  rm -f -- "$site_dir/$arch/$repo_name.$extension" "$site_dir/$arch/$repo_name.$extension.sig"
  install -m 644 "$site_dir/$arch/$repo_name.$extension.tar.gz" "$site_dir/$arch/$repo_name.$extension"
  install -m 644 "$site_dir/$arch/$repo_name.$extension.tar.gz.sig" "$site_dir/$arch/$repo_name.$extension.sig"
  rm -f -- "$site_dir/$arch/$repo_name.$extension.tar.gz" "$site_dir/$arch/$repo_name.$extension.tar.gz.sig"
done

find "$site_dir" -type f \( -name '*.old' -o -name '*.old.sig' \) -delete

symlink="$(find "$site_dir" -type l -print -quit)"
if [[ -n "$symlink" ]]; then
  echo "error: published site contains symlinks" >&2
  find "$site_dir" -type l -print >&2
  exit 1
fi

for required in \
  "$site_dir/$arch/$repo_name.db" \
  "$site_dir/$arch/$repo_name.db.sig" \
  "$site_dir/$arch/$repo_name.files" \
  "$site_dir/$arch/$repo_name.files.sig"; do
  if [[ ! -s "$required" ]]; then
    echo "error: missing required repository file: $required" >&2
    exit 1
  fi
done

install -m 644 key/padidnet.asc "$site_dir/padidnet.asc"
install -m 644 key/fingerprint.txt "$site_dir/fingerprint.txt"
install -m 755 scripts/add-repo.sh "$site_dir/add-repo.sh"

source_index="$(<web/index.html)"
printf '%s\n' "${source_index//@@FINGERPRINT@@/$fingerprint_file}" > "$site_dir/index.html"

if [[ -n "$build_commit" ]]; then
  printf '{"commit":"%s","run_id":"%s"}\n' "$build_commit" "$build_run_id" > "$site_dir/build.json"
fi

(
  cd "$site_dir/$arch"
  sha256sum ./*.pkg.tar.zst > SHA256SUMS
)

echo "Published repository files:"
find "$site_dir" -type f -printf '%P\n' | sort
