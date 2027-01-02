#!/bin/bash
# Build Volant Dev, put it in /Applications and open it. Volant itself is never touched.
#
#   Scripts/install-dev.sh              the checkout you are in, or this script's own
#   Scripts/install-dev.sh PATH         another checkout or worktree
#   Scripts/install-dev.sh --no-build   install what is already built there
#
# The running Volant Dev quits only once the new build is ready, and the old copy comes back if the
# install fails. Settings, notes and history are kept: they live outside the app.
set -euo pipefail
usage() { sed -n '4,6s/^# *//p' "$0"; }
build=true
checkout=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-build) build=false ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    *) [[ -z "$checkout" ]] || { echo "Give one checkout." >&2; exit 2; }; checkout="$1" ;;
  esac
  shift
done
is_volant() { [[ -f "$1/project.yml" && -x "$1/Scripts/build.sh" && -d "$1/Volant" ]]; }
if [[ -n "$checkout" ]]; then
  root="$(cd "$checkout" && git rev-parse --show-toplevel)"
else
  root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  is_volant "$root" || root="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
fi
is_volant "$root" || { echo "$root is not a Volant checkout. Run this in one, or give its path." >&2; exit 2; }

bundle_id="com.mysticcoders.volant.dev"
source_app="$root/build/Build/Products/Debug/Volant.app"
applications="${VOLANT_DEV_APPLICATIONS:-/Applications}"
destination="$applications/Volant Dev.app"
branch="$(git -C "$root" branch --show-current)"
echo "Volant Dev from ${branch:-a detached commit} ($(git -C "$root" rev-parse --short HEAD)) in $root"
if [[ "$build" == true ]]; then "$root/Scripts/build.sh"; fi
[[ -d "$source_app" ]] || { echo "Nothing is built there yet; run without --no-build." >&2; exit 1; }
found="$(plutil -extract CFBundleIdentifier raw "$source_app/Contents/Info.plist")"
[[ "$found" == "$bundle_id" ]] || { echo "Expected $bundle_id, found $found. Nothing was installed." >&2; exit 1; }

# Stage and verify a fresh bundle first, as Scripts/install.sh does.
staging="$(mktemp -d "$applications/.volant-dev-install.XXXXXX")"
cleanup() {
  if [[ ! -e "$destination" && -d "$staging/Previous.app" ]]; then mv "$staging/Previous.app" "$destination"; fi
  rm -rf "$staging"
}
trap cleanup EXIT
ditto "$source_app" "$staging/Volant Dev.app"
codesign --verify --deep --strict "$staging/Volant Dev.app"

running() { [[ "$(osascript -e "application id \"$bundle_id\" is running" 2>/dev/null)" == true ]]; }
if running; then
  osascript -e "tell application id \"$bundle_id\" to quit"
  for _ in {1..40}; do running || break; sleep 0.25; done
  if running; then echo "Volant Dev is still open, perhaps with something unsaved. Quit it and try again." >&2; exit 1; fi
fi
if [[ -e "$destination" ]]; then mv "$destination" "$staging/Previous.app"; fi
mv "$staging/Volant Dev.app" "$destination"
open "$destination"
echo "installed and opened: $destination"
