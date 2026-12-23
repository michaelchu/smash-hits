#!/bin/sh
set -eu

contents=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)
godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
if [ ! -x "$godot" ]; then
	printf 'Smash Hits needs the local Godot executable at %s\n' "$godot" >&2
	exit 1
fi
export SMASH_KEYBOARDS="$contents/MacOS/SmashKeyboards"
exec "$godot" --main-pack "$contents/Resources/Smash Hits.pck" "$@"
