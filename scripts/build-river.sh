#!/usr/bin/env bash
# Package the neighbouring River checkout for the embedded public-network node.
# The development container uses its own signing identity, never production keys.
set -euo pipefail
source "$(dirname "$0")/env.sh"
river="${RIVER_DIR:-$APPKIT_DIR/../river}"
river="$(cd "$river" && pwd)"
out="$BUILD_DIR/river"
mkdir -p "$out"
assets="$(mktemp -d "$out/LocalRiver.XXXXXX")"
trap 'rm -rf "$assets"' EXIT
# Keep mobile builds separate from desktop River and Core build outputs.
export CARGO_TARGET_DIR="$out/target"
cd "$river"

cargo make check-dx-version
cargo make build-tailwind
host="$(rustc -vV | sed -n 's/^host: //p')"
cargo build --locked --release -p web-container-tool --target "$host" --target-dir target/native
tool="$river/target/native/$host/release/web-container-tool"
# Keep the app identity stable: River scopes saved rooms to this contract.
# Signed state versions update its UI without creating a new storage origin.
key_file="${RIVER_DEV_KEY_FILE:-$APPKIT_DIR/.river-dev-keys.toml}"
if [ ! -f "$key_file" ]; then
  mkdir -p "$(dirname "$key_file")"
  "$tool" generate --output "$key_file"
  chmod 600 "$key_file"
fi
"$tool" export-parameters --parameters "$assets/parameters" --key-file "$key_file"
cp published-contract/web_container_contract.wasm "$assets/contract.wasm"
id="$(fdev get-contract-id --code "$assets/contract.wasm" --parameters "$assets/parameters")"
printf '%s\n' "$id" > "$assets/instance-id"

# dx's explicit base path is baked into asset! URLs in the Wasm. A separate
# target directory also keeps desktop builds from overwriting these assets.
(cd ui && dx build --release --base-path "v1/contract/web/$id")
public="$CARGO_TARGET_DIR/dx/river-ui/release/web/public"
grep -qF "$id" "$public/index.html"
COPYFILE_DISABLE=1 tar -cJf "$out/webapp.tar.xz" -C "$public" .
"$tool" sign --input "$out/webapp.tar.xz" --output "$out/metadata" \
  --parameters "$assets/parameters" --version "$(date +%s)" --key-file "$key_file"
python3 - "$out" "$assets" <<'PY'
import pathlib, struct, sys
root = pathlib.Path(sys.argv[1])
metadata = (root / 'metadata').read_bytes()
archive = (root / 'webapp.tar.xz').read_bytes()
(pathlib.Path(sys.argv[2]) / 'state').write_bytes(
    struct.pack('>Q', len(metadata)) + metadata + struct.pack('>Q', len(archive)) + archive)
PY
"$tool" inspect --state "$assets/state" --parameters "$assets/parameters"
git rev-parse HEAD > "$assets/revision"
rm -rf "$out/LocalRiver"
mv "$assets" "$out/LocalRiver"
trap - EXIT
echo "Local River: $id ($out/LocalRiver)"
