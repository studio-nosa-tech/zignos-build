#!/bin/sh
# Build the ZIGNOS GUI installer. Run on the build host (same Qt as the
# Live desktop), before sanitize-desktop.sh.
set -eu

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
cd "$HERE"

command -v cmake >/dev/null 2>&1 || {
	echo "gui/build.sh: cmake is required" >&2
	exit 1
}
command -v ninja >/dev/null 2>&1 || {
	echo "gui/build.sh: ninja is required" >&2
	exit 1
}

cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release "$@"
cmake --build build

printf '\nGUI installer built: %s\n' "$HERE/build/zignos-installer-gui"
