#!/usr/bin/env bash
# Build the offline Windows x64 installer using Node.js, npm, Go, curl and zip.
# Run npm ci and npm run db:generate before building.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$PWD"
VERSION="$(node -p 'require("./package.json").version')"
OUT="${1:-$ROOT/release/ArdHavaleh-Setup-$VERSION-x64.exe}"
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"

BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
PAYLOAD="$BUILD/payload"
CACHE="${ARD_WINDOWS_CACHE_DIR:-$BUILD/downloads}"
mkdir -p "$PAYLOAD"/{runtime,prisma,scripts} "$CACHE"
CACHE="$(cd "$CACHE" && pwd)"

download() {
  local url="$1" output="$2"
  if [[ ! -f "$output" ]]; then
    curl --fail --silent --show-error --location --retry 2 "$url" -o "$output.part"
    mv "$output.part" "$output"
  fi
}

verify_sha256() {
  printf '%s  %s\n' "$1" "$2" | shasum -a 256 -c -
}

NODE_VERSION=24.22.3
NODE_PACKAGE="node-v$NODE_VERSION-win-x64"
NODE_ZIP="$CACHE/$NODE_PACKAGE.zip"
download "https://nodejs.org/dist/v$NODE_VERSION/$NODE_PACKAGE.zip" "$NODE_ZIP"
verify_sha256 e612af99f626ab415ea225af6bce5c971feb448cb5cae250bb1c3fa50c5f7d9f "$NODE_ZIP"
unzip -p "$NODE_ZIP" "$NODE_PACKAGE/node.exe" > "$PAYLOAD/runtime/node.exe"
unzip -p "$NODE_ZIP" "$NODE_PACKAGE/LICENSE" > "$PAYLOAD/runtime/LICENSE"

cp package.json package-lock.json DEPLOY.md "$PAYLOAD/"
(
  cd "$PAYLOAD"
  npm ci --include=dev --ignore-scripts --no-audit --no-fund --no-bin-links --os=win32 --cpu=x64
)

ENGINE_VERSION="$(node -p 'require("@prisma/engines-version").enginesVersion')"
ENGINE_DIR="$PAYLOAD/node_modules/@prisma/engines"
# Prisma's CDN and its Windows runtime use different names for this DLL.
QUERY_ENGINE_NAME="$(node -p 'require("@prisma/get-platform").getNodeAPIName("windows", "fs")')"
for engine in schema-engine.exe query_engine.dll.node; do
  url="https://binaries.prisma.sh/all_commits/$ENGINE_VERSION/windows/$engine.gz"
  cached="$CACHE/$ENGINE_VERSION-$engine.gz"
  download "$url" "$cached"
  download "$url.sha256" "$cached.sha256"
  verify_sha256 "$(awk '{print $1}' "$cached.sha256")" "$cached"
  case "$engine" in
    schema-engine.exe) engine_file=schema-engine-windows.exe ;;
    query_engine.dll.node) engine_file="$QUERY_ENGINE_NAME" ;;
  esac
  gzip -dc "$cached" > "$ENGINE_DIR/$engine_file"
done

HOST_SCHEMA_ENGINE="$(find "$ROOT/node_modules/@prisma/engines" -maxdepth 1 -type f -name 'schema-engine-*' ! -name '*.exe' -print -quit)"
if [[ -z "$HOST_SCHEMA_ENGINE" ]]; then
  echo 'A native Prisma schema engine is required. Run npm ci before building.' >&2
  exit 1
fi
awk '{print} /provider = "prisma-client-js"/ {print "  binaryTargets = [\"windows\"]"}' \
  prisma/schema.prisma > "$PAYLOAD/prisma/schema.prisma"
(
  cd "$PAYLOAD"
  CHECKPOINT_DISABLE=1 PRISMA_GENERATE_SKIP_AUTOINSTALL=1 PRISMA_SCHEMA_ENGINE_BINARY="$HOST_SCHEMA_ENGINE" \
    PRISMA_QUERY_ENGINE_LIBRARY="$ENGINE_DIR/$QUERY_ENGINE_NAME" node node_modules/prisma/build/index.js generate
)
cmp "$ENGINE_DIR/$QUERY_ENGINE_NAME" "$PAYLOAD/node_modules/.prisma/client/$QUERY_ENGINE_NAME"
cp -R prisma/migrations "$PAYLOAD/prisma/"
cp scripts/init-env.mjs scripts/windows/run-production.mjs "$PAYLOAD/scripts/"
cp scripts/windows/setup.ps1 "$PAYLOAD/"

node node_modules/typescript/bin/tsc -p scripts/windows/tsconfig.json --outDir "$PAYLOAD"
npm run build -- --outDir "$PAYLOAD/dist" --emptyOutDir
(
  cd "$PAYLOAD"
  zip -q -r "$BUILD/payload.zip" .
)

cp scripts/windows/main.go "$BUILD/"
(
  cd "$BUILD"
  GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags='-s -w' -o installer.exe main.go
)
mv "$BUILD/installer.exe" "$OUT"
printf 'Built %s\n' "$OUT"
shasum -a 256 "$OUT"
