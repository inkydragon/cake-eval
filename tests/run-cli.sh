#!/bin/sh
# Shared by the standalone .mbtx checks, including calls outside the checkout.
set -eu
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
target=${CAKE_EVAL_CLI_TARGET-native}
base="$root/_build/$target/debug/build/cmd/cake-eval/cake-eval"
if [ "${1-}" = --test-preflight ]; then
  echo "Testing CakeEval CLI target: $target"
  set -- --version
fi
case "$target" in
  native) set -- "$base.exe" "$@" ;;
  wasm) set -- moonrun "$base.wasm" -- "$@" ;;
  *) echo "Expected CAKE_EVAL_CLI_TARGET=native or wasm, got '$target'" >&2; exit 2 ;;
esac
exec "$@"
