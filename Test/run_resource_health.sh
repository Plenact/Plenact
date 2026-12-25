#!/bin/sh
set -eu
runner_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec python3 -B "$runner_dir/Performance/run.py" "$@"
