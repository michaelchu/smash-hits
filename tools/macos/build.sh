#!/bin/sh
set -eu

fail() {
	printf '%s\n' "$*" >&2
	exit 1
}

mode=${1:-local}
destination=${2:-}
usage="Usage: $0 [local|portable] [path/to/SmashHits.app]"
[ "$#" -le 2 ] || fail "$usage"
case "$mode" in local|portable) ;; *) fail "$usage" ;; esac
tools=$(CDPATH= cd -P "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -P "$tools/../.." && pwd)
default="$root/build/SmashHits.app"
destination=${destination:-"$default"}
case "$destination" in *.app) ;; *) fail "$usage" ;; esac
case "$destination" in /*) ;; *) destination="$PWD/$destination" ;; esac
parent=$(CDPATH= cd -P "$(dirname "$destination")" && pwd) || fail "Missing output directory"
destination="$parent/$(basename "$destination")"
[ ! -L "$destination" ] || fail "Refusing to replace a link: $destination"
id=
if [ -e "$destination" ]; then
	[ "$destination" = "$default" ] || fail "Choose a new destination. Already exists: $destination"
	id=$(/usr/bin/plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist")
	[ "$id" = "local.smashhits.game" ] || fail "Unrecognized app: $destination"
fi

godot=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
[ -x "$godot" ] || fail "Set GODOT to the absolute path of the Godot 4.8 executable."

# Keep editor imports, logs and preferences separate from the checkout and
# the developer's editor. Only the finished bundle leaves the staging area.
work=$(mktemp -d "$parent/.smash-hits-build.XXXXXX")
trap 'rm -rf "$work"' EXIT
project="$work/project"
app="$work/SmashHits.app"
pack="$work/SmashHits.pck"
notice="$work/GODOT_COPYRIGHT.txt"
templates="$HOME/Library/Application Support/Godot/export_templates"
export HOME="$work/home" CFFIXED_USER_HOME="$work/home" TMPDIR="$work/"
mkdir -p "$project" "$HOME"
if [ "$mode" = portable ]; then
	version=$("$godot" --version)
	tag=${version%%.official.*}
	template="$templates/$tag/macos.zip"
	[ -f "$template" ] || fail "Portable export needs $template. Use local without templates."
	isolated="$HOME/Library/Application Support/Godot/export_templates/$tag"
	mkdir -p "$isolated"
	cp "$template" "$isolated/macos.zip"
fi
cp -R "$root/project.godot" "$root/export_presets.cfg" "$root/assets" \
	"$root/data" "$root/scenes" "$root/src" "$project/"
"$tools/build-keyboards.sh" "$work/SmashKeyboards"
cd "$work"

run_godot() {
	step=$1
	shift
	if ! "$godot" --headless --log-file "$work/$step.log" "$@" >"$work/output" 2>&1 \
			|| grep -Eq 'SCRIPT ERROR:|ERROR: (Failed|Cannot open|Error loading)' "$work/output"; then
		cat "$work/output" >&2
		fail "Godot failed during $step."
	fi
}

verify_pack() {
	[ -s "$1" ] || fail "Missing game pack at $1"
	run_godot verify --main-pack "$1" --script "$tools/verify.gd" -- "$project/assets/models/"*.glb
	grep '^Packed game OK' "$work/output" || fail "Packed game check did not finish."
}

printf 'Building a %s app with Godot...\n' "$mode"
run_godot import --path "$project" --import
run_godot notices --path "$project" --script "$tools/notices.gd" -- "$notice"
[ -s "$notice" ] || fail "Godot license notices were not generated."
run_godot pack --path "$project" --export-pack macOS "$pack"
verify_pack "$pack"

if [ "$mode" = local ]; then
	mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/SmashHits.iconset"
	cp "$work/SmashKeyboards" "$app/Contents/MacOS/"
	cp "$tools/Info.plist" "$app/Contents/"
	cp "$tools/launch.sh" "$app/Contents/MacOS/SmashHits"
	chmod +x "$app/Contents/MacOS/SmashHits"
	mv "$pack" "$app/Contents/Resources/"
	cp "$notice" "$app/Contents/Resources/"
	run_godot icon --path "$project" --script "$tools/icon.gd" -- "$work/SmashHits.iconset"
	/usr/bin/iconutil -c icns -o "$app/Contents/Resources/SmashHits.icns" "$work/SmashHits.iconset"
else
	# Add the file to the temporary template before Godot signs the bundle.
	# This preserves the exporter's own entitlements and sealed resources.
	resources="macos_template.app/Contents/Resources"
	mkdir -p "$resources" macos_template.app/Contents/MacOS
	cp "$work/SmashKeyboards" macos_template.app/Contents/MacOS/
	/usr/bin/zip -q "$isolated/macos.zip" macos_template.app/Contents/MacOS/SmashKeyboards
	cp "$notice" "$resources/"
	/usr/bin/zip -q "$isolated/macos.zip" "$resources/GODOT_COPYRIGHT.txt"
	run_godot release --path "$project" --export-release macOS "$app"
	verify_pack "$app/Contents/Resources/"*.pck
	/usr/bin/codesign --verify --deep --strict "$app"
fi
[ -x "$app/Contents/MacOS/SmashKeyboards" ] || fail "Missing keyboard helper"
cmp "$notice" "$app/Contents/Resources/GODOT_COPYRIGHT.txt"
/usr/bin/plutil -lint "$app/Contents/Info.plist" >/dev/null
executable=$(/usr/bin/plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")
godot="$app/Contents/MacOS/$executable" run_godot startup --quit-after 4

clang "$tools/install.c" -o "$work/install"
if [ -n "${id:-}" ]; then
	"$work/install" "$app" "$destination" swap
	printf 'Updated %s\n' "$destination"
else
	"$work/install" "$app" "$destination"
	printf 'Created %s\n' "$destination"
fi
