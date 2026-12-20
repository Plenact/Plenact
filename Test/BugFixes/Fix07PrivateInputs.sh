#!/bin/sh
# Validate the tracked checkout, Debug fallback and stale Release resource cleanup.
set -eu
cd "$(dirname "$0")/../.."
for file in "Media/User/Profile Shot.jpg" Work/Development/SavedPlaces.local.json Work/Development/SavedPlaces.local.xcconfig; do
    git check-ignore -q "$file" || { echo "Private file tracked or not ignored: $file"; exit 1; }
done
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export SRCROOT="$PWD" TARGET_BUILD_DIR="$temp" UNLOCALIZED_RESOURCES_FOLDER_PATH=app
mkdir "$temp/app"
output="$temp/app/PlenactDevelopmentPlaces.json"
unset PLENACT_DEVELOPMENT_PLACES_INPUT
CONFIGURATION=Debug sh Tools/BundleDevelopmentSavedPlaces.sh
test ! -e "$output"
export PLENACT_DEVELOPMENT_PLACES_INPUT="$temp/example.json"
cp Test/BugFixes/Fix07Places.example.json "$temp/example.json"
CONFIGURATION=Debug sh Tools/BundleDevelopmentSavedPlaces.sh
cmp "$temp/example.json" "$output"
CONFIGURATION=Release sh Tools/BundleDevelopmentSavedPlaces.sh
test ! -e "$output"
if [ "$#" -gt 0 ]; then
    test -d "$1"
    test -z "$(find "$1" \( -name 'Profile Shot.jpg' -o -name 'SavedPlaces.local.*' -o -name PlenactDevelopmentPlaces.json \) -print)"
fi
echo "Private input checks passed"
