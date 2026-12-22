#!/bin/sh
# Run a whole suite with one private moonx cache. Only the launcher switches
# MOON_HOME, so the compiler running the .mbtx scripts keeps its own toolchain.
set -eu
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
wasm="$root/_build/wasm/release/build/cmd/cake-eval/cake-eval.wasm"
version=$(moonrun "$wasm" -- --version)
home=$(mktemp -d)
trap 'rm -r -- "$home"' EXIT
dir="$home/registry/cache/assets/inkydragon/cake-eval/$version/cmd/cake-eval"
mkdir -p "$dir"
cp "$wasm" "$dir/"
toolchain=$(dirname "$(dirname "$(realpath "$(command -v moon)")")")
ln -s "$toolchain/bin" "$home/bin"
ln -s "$toolchain/lib" "$home/lib"
export CAKE_EVAL_CLI_TARGET=moonx CAKE_EVAL_TEST_HOME="$home" CAKE_EVAL_TEST_VERSION="$version"
"$@"
