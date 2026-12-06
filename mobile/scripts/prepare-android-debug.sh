#!/usr/bin/env bash
# Prepare the Windows debug runner from the current, code-generated Flutter checkout.
set -euo pipefail
src=$(cd "$(dirname "$0")/../.." && pwd -P)
workspace=$(dirname "$src")
out="$workspace/.android-build/current"
mkdir -p "$out"
[[ "$(realpath "$out")" == "$workspace/.android-build/current" ]] || exit 1

# Mirror only build inputs. Gradle, Pub and Rust keep their caches between runs.
for path in mobile/lib mobile/bin mobile/packages/ui mobile/assets mobile/fonts mobile/shaders \
            mobile/generated/openapi mobile/android native; do
  dest="$out/$path"
  mkdir -p "$dest"
  [[ "$(realpath "$dest")" == "$out/$path" ]] || exit 1
  rsync -rt --delete --exclude='.dart_tool/' --exclude='build/' --exclude='target/' \
    --exclude='.gradle/' --exclude='.kotlin/' --exclude='*.jks' --exclude='*.keystore' \
    --exclude='key.properties' --exclude='local.properties' --exclude='hs_err_*' \
    --exclude='gradlew' --exclude='gradlew.bat' --exclude='gradle-wrapper.jar' "$src/$path/" "$dest/"
done
cp "$src/mobile/"{pubspec.yaml,pubspec.lock,.metadata} "$out/mobile/"

# Apply the project's own branding transforms on a private copy. The source checkout,
# including any local changes, stays available for editing and Flutter tests.
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage"/{mobile,design,web/static,docs/static/img}
cp -r "$src/branding" "$stage/branding"
cp -r "$src/i18n" "$stage/i18n"
cp -r "$out/mobile/assets" "$stage/mobile/assets"
mkdir -p "$stage/mobile/android/app"
cp -r "$out/mobile/android/app/src" "$stage/mobile/android/app/src"
cp "$out/mobile/android/app/build.gradle" "$stage/mobile/android/app/"
cp "$out/mobile/pubspec.yaml" "$stage/mobile/"
mkdir -p "$stage/mobile/lib/services"
cp "$out/mobile/lib/services/oauth.service.dart" "$stage/mobile/lib/services/"
if ! command -v node >/dev/null; then
  for binary in "$HOME"/.vscode-server/bin/*/node "$HOME"/.nvm/versions/node/*/bin/node; do
    if [[ -x "$binary" ]]; then export PATH="$(dirname "$binary"):$PATH"; break; fi
  done
fi
export FORK_VERSION="${FORK_VERSION:-$(git -C "$src" describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*')}"
source "$stage/branding/scripts/apply-branding.sh"
patch_versions
patch_assets >/dev/null
patch_android
patch_oauth_callback
patch_i18n
node "$stage/i18n/gallery/merge.mjs"
mkdir -p "$out/i18n/gallery/merged"
rsync -rt --checksum --delete "$stage/i18n/gallery/merged/" "$out/i18n/gallery/merged/"
rsync -rt --checksum "$stage/mobile/" "$out/mobile/"
