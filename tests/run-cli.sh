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
  moonx)
    : "${CAKE_EVAL_TEST_HOME:?Run via tests/with-moonx.sh}" "${CAKE_EVAL_TEST_VERSION:?Missing version}"
    export MOON_HOME="$CAKE_EVAL_TEST_HOME" MOON_REGISTRY_CACHE="$CAKE_EVAL_TEST_HOME/registry/cache"
    set -- moonx "inkydragon/cake-eval/cmd/cake-eval@$CAKE_EVAL_TEST_VERSION" "$@"
    ;;
  *) echo "Expected CAKE_EVAL_CLI_TARGET=native, wasm or moonx, got '$target'" >&2; exit 2 ;;
esac
exec "$@"
