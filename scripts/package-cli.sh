#!/bin/sh
# Build and package a self-contained DengUI CLI + SDK prefix bundle:
#   <prefix>/bin/dengui
#   <prefix>/share/dengui/   (runtime SDK packages, hosts, templates)
#
# Usage:
#   scripts/package-cli.sh [--out <tarball.tar.gz>] [--prefix <install_dir>] [--skip-build]
#
# Examples:
#   scripts/package-cli.sh --prefix "$HOME/.dengui/current"
#   scripts/package-cli.sh --out dist/dengui-darwin-arm64.tar.gz

set -eu

REPO_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
OUT_TARBALL=""
INSTALL_PREFIX=""
SKIP_BUILD=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --out)
      OUT_TARBALL="$2"
      shift 2
      ;;
    --prefix)
      INSTALL_PREFIX="$2"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    -h|--help)
      sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$REPO_ROOT/moon.mod" | head -n 1)"
if [ -z "$VERSION" ]; then
  VERSION="0.0.0"
fi
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64) ARCH="x86_64" ;;
  arm64|aarch64) ARCH="arm64" ;;
esac

if [ -z "$OUT_TARBALL" ] && [ -z "$INSTALL_PREFIX" ]; then
  OUT_TARBALL="$REPO_ROOT/dist/dengui-${VERSION}-${OS}-${ARCH}.tar.gz"
fi

if [ "$SKIP_BUILD" -eq 0 ]; then
  echo "==> Building dengui CLI (native release)"
  (cd "$REPO_ROOT" && moon build --target native --release scripts/cmd/dengui)
fi

CLI_BIN="$REPO_ROOT/_build/native/release/build/scripts/cmd/dengui/dengui.exe"
if [ ! -f "$CLI_BIN" ]; then
  echo "CLI binary not found at $CLI_BIN" >&2
  exit 1
fi

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/dengui-pkg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

PREFIX_DIR="$STAGE/prefix"
SDK_DIR="$PREFIX_DIR/share/dengui"
mkdir -p "$PREFIX_DIR/bin" "$SDK_DIR/scripts"

cp "$CLI_BIN" "$PREFIX_DIR/bin/dengui"
chmod 755 "$PREFIX_DIR/bin/dengui"

# Copy runtime SDK files (exclude demos, testing, benchmarks, website, branding, _build)
cp "$REPO_ROOT/moon.mod" "$SDK_DIR/moon.mod"
cp "$REPO_ROOT/LICENSE" "$SDK_DIR/LICENSE"

for dir in bridge codegen core i18n internal motion navigation realtime tokens ui v3 wire_v3 hosts; do
  if [ -d "$REPO_ROOT/$dir" ]; then
    cp -R "$REPO_ROOT/$dir" "$SDK_DIR/$dir"
  fi
done

if [ -d "$REPO_ROOT/scripts/templates" ]; then
  cp -R "$REPO_ROOT/scripts/templates" "$SDK_DIR/scripts/templates"
fi

# Strip build caches and editor clutter from the packaged SDK
find "$SDK_DIR" \( \
  -name ".DS_Store" -o \
  -name "_build" -o \
  -name ".build" -o \
  -name "build" -o \
  -name ".gradle" -o \
  -name "node_modules" \
\) -prune -exec rm -rf {} +

if [ -n "$INSTALL_PREFIX" ]; then
  mkdir -p "$(dirname "$INSTALL_PREFIX")"
  TMP_INSTALL="${INSTALL_PREFIX}.staging.$$"
  rm -rf "$TMP_INSTALL"
  cp -R "$PREFIX_DIR" "$TMP_INSTALL"
  rm -rf "$INSTALL_PREFIX"
  mv "$TMP_INSTALL" "$INSTALL_PREFIX"
  echo "installed: $INSTALL_PREFIX"
  echo "  binary:  $INSTALL_PREFIX/bin/dengui"
  echo "  sdk:     $INSTALL_PREFIX/share/dengui"
fi

if [ -n "$OUT_TARBALL" ]; then
  mkdir -p "$(dirname "$OUT_TARBALL")"
  tar -czf "$OUT_TARBALL" -C "$PREFIX_DIR" bin share
  echo "packaged: $OUT_TARBALL"
fi
