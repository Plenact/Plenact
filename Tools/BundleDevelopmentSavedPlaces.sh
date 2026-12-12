#!/bin/sh
# Optional local profile defaults are copied only into Debug app bundles.
set -eu

task_places_source="${PLENACT_DEVELOPMENT_PLACES_INPUT:-${SRCROOT}/Work/Development/README.md}"
task_places_output="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/PlenactDevelopmentPlaces.json"
if [ "${CONFIGURATION}" = "Debug" ] && [ "${task_places_source##*.}" = "json" ] && [ -f "${task_places_source}" ]; then
    /bin/cp "${task_places_source}" "${task_places_output}"
else
    # Clear a stale resource when a local configuration is removed or the build changes.
    /bin/rm -f "${task_places_output}"
fi
