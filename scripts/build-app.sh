#!/usr/bin/env bash
# Builds Tessera.app from the SwiftPM executable and signs it: with $TESSERA_CODESIGN_IDENTITY when set
# ("-" for ad-hoc), otherwise with the first code-signing identity in your keychain.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
python3 "$root/scripts/check-vendor.py" >&2
configuration=${CONFIGURATION:-release}
app="${TESSERA_APP_PATH:-$root/.build/app/Tessera.app}"
contents="$app/Contents"
scratch="${TESSERA_SCRATCH_PATH:-$root/.build}"

build_sys=()
if [[ -n "${TESSERA_BUILD_SYSTEM:-}" ]]; then
  build_sys=(--build-system "$TESSERA_BUILD_SYSTEM")
fi
swift build --package-path "$root" --scratch-path "$scratch" -c "$configuration" ${build_sys[@]+"${build_sys[@]}"} --product Tessera >&2
swift build --package-path "$root" --scratch-path "$scratch" -c "$configuration" ${build_sys[@]+"${build_sys[@]}"} --product tessera-cli >&2
bin_dir=$(swift build --package-path "$root" --scratch-path "$scratch" -c "$configuration" ${build_sys[@]+"${build_sys[@]}"} --show-bin-path)

/bin/rm -rf "$app"
mkdir -p "$contents/MacOS" "$contents/Resources" "$contents/Helpers"
/usr/bin/ditto "$bin_dir/Tessera" "$contents/MacOS/Tessera"
# Optional native UI command. Accord alone publishes agent skills.
/usr/bin/ditto "$bin_dir/tessera-cli" "$contents/Helpers/tessera-cli"
# A pinned standalone dependency, not a second Tessera implementation of Accord.
accord_root="$root/Vendor/Accord"
[[ -f "$accord_root/src/cli.mjs" ]] || { echo 'Run scripts/vendor-accord.py with a qualified Accord package first.' >&2; exit 1; }
node_binary=${TESSERA_NODE_BINARY:-$(command -v node)}
node_root=$(dirname "$(dirname "$node_binary")")
node_license=${TESSERA_NODE_LICENSE:-$node_root/LICENSE}
[[ -f "$node_license" ]] || { echo 'Set TESSERA_NODE_LICENSE to the Node distribution license.' >&2; exit 1; }
"$node_binary" -e 'require("node:sqlite"); if (Number(process.versions.node.split(".")[0]) < 22) process.exit(1)'
/usr/bin/ditto "$accord_root" "$contents/Resources/Accord"
/usr/bin/ditto "$node_binary" "$contents/Helpers/node"
/usr/bin/ditto "$node_license" "$contents/Resources/Accord/LICENSE-NODE"
/usr/bin/ditto "$root/Resources/Info.plist" "$contents/Info.plist"
if [[ -f "$root/Resources/AppIcon.icns" ]]; then
  /usr/bin/ditto "$root/Resources/AppIcon.icns" "$contents/Resources/AppIcon.icns"
fi
for bundle in "$bin_dir"/*.bundle; do
  [[ -d "$bundle" ]] && /usr/bin/ditto "$bundle" "$contents/Resources/$(basename "$bundle")"
done
for notice in LICENSE THIRD_PARTY_NOTICES.md LICENSES; do
  /usr/bin/ditto "$root/$notice" "$contents/Resources/$notice"
done

identity=${TESSERA_CODESIGN_IDENTITY:-}
if [[ -z "$identity" ]]; then
  identity=$(/usr/bin/security find-identity -v -p codesigning 2>/dev/null \
    | /usr/bin/sed -nE 's/^[[:space:]]*[0-9]+\) ([[:xdigit:]]+) ".*"$/\1/p' | /usr/bin/head -n 1)
fi
if [[ -z "$identity" ]]; then
  identity="-"
  echo "warning: no code-signing identity; Accessibility permission will need re-granting after each build" >&2
fi
echo "signing with: $(/usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -F "$identity" | /usr/bin/sed -nE 's/.*"(.*)"$/\1/p' | /usr/bin/head -n 1 || true) ($identity)" >&2
sign_options=(--force --sign "$identity")
if [[ "${TESSERA_DISTRIBUTION:-0}" == 1 ]]; then
  sign_options+=(--options runtime --timestamp)
fi
/usr/bin/codesign "${sign_options[@]}" "$contents/Helpers/tessera-cli"
/usr/bin/codesign "${sign_options[@]}" --entitlements "$root/scripts/node-entitlements.plist" "$contents/Helpers/node"
/usr/bin/codesign "${sign_options[@]}" "$app"
/usr/bin/codesign --verify --deep --strict "$app"
echo "$app"
