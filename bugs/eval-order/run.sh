#!/bin/sh
set -eu
# Defaults to all targets. Pass e.g. js --release to test the optimized build.
exec python3 "$(dirname "$0")/../repro.py" eval-order "$@"
