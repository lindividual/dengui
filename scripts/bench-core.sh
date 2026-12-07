#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exec moon run bench --target native --release "$@"
