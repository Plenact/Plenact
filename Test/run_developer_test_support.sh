#!/bin/sh
set -eu
runner_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec python3 "$runner_dir/Runner/run_tests.py" developer_test_support "$@"
