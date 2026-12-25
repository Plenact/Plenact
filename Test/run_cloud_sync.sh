#!/bin/sh
set -eu
runner_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cache="$HOME/Library/Caches/Plenact/CloudSync/openssl-venv"
if [ -n "${VIRTUAL_ENV:-}" ]; then
    python="$VIRTUAL_ENV/bin/python"
elif [ -x "$cache/bin/python" ]; then
    python="$cache/bin/python"
else
    python=python3
fi
if ! "$python" -B -c 'import ssl, sys; sys.exit(not (ssl.OPENSSL_VERSION.startswith("OpenSSL ") and ssl.OPENSSL_VERSION_INFO >= (1, 1, 1)))'; then
    echo "Use Python with OpenSSL 1.1.1 or newer. See Test/CloudSync/README.md." >&2
    exit 2
fi
if ! "$python" -B -c 'import jsonschema, jcs, tzdata' 2>/dev/null; then
    echo "Missing Python dependencies. See Test/CloudSync/README.md for setup." >&2
    exit 2
fi
exec "$python" -B "$runner_dir/CloudSync/run.py" "$@"
