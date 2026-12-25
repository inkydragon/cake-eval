#!/bin/sh
# Linux: Python 3, MoonBit, Bubblewrap, prlimit, timeout. JS also needs Node.js.
# run.sh [all|wasm-gc|wasm|js|native|llvm] [ice|original|all]
# Defaults to all targets and ice. Original needs unzip and _build/modules/<sha256>.zip.
# See logs/<target>/<mode>.log. Returns the first nonzero exit after all runs.
set -eu
exec python3 "$(dirname "$0")/../repro.py" command "$@"
