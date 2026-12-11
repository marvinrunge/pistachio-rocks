#!/usr/bin/env bash
# Checks that an APK suits Android TV, Google TV and Fire TV (see
# godot/addons/android_tv/): it is listed in the TV launcher with a banner, and
# installs without a touch screen.
#     check_tv.sh <build-tools directory> <apk>
set -euo pipefail
build_tools="$1"
apk="$2"
badging="$("$build_tools/aapt2" dump badging "$apk")"
manifest="$("$build_tools/aapt2" dump xmltree --file AndroidManifest.xml "$apk")"
failures=0

check() {
  local what="$1" pattern="$2" text="$3"
  if grep -qE -- "$pattern" <<< "$text"; then
    echo "TV: $what"
  else
    echo "::error::$apk: $what is missing."
    failures=$((failures + 1))
  fi
}

# aapt2 lists no launchable activity for Godot's launcher activity-alias, so
# the TV launcher category is looked up in the manifest itself.
check "TV launcher entry (LEANBACK_LAUNCHER)" '"android\.intent\.category\.LEANBACK_LAUNCHER"' "$manifest"
check "TV banner" "^application: .* banner='[^']+'" "$badging"
for feature in android.hardware.touchscreen android.hardware.faketouch android.software.leanback android.hardware.gamepad; do
  check "$feature declared optional" "^ *uses-feature-not-required: name='${feature//./\\.}'" "$badging"
done
if grep -E "^ *uses-feature: name='android\.hardware\.(touchscreen|faketouch|camera)" <<< "$badging"; then
  echo "::error::$apk requires hardware that TVs lack."
  failures=$((failures + 1))
fi
exit $((failures > 0))
