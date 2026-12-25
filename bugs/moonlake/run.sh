#!/bin/sh
set -eu
# The published failure and the fixed input both exit 2 on wasm-gc.
exec python3 "$(dirname "$0")/../repro.py" moonlake "${1:-wasm-gc}" "${2:-all}"
