///|
/// Isolate PID, network and filesystem views. Never bind the user's entire
/// Moon home: it can contain registry credentials.
fn isolation() -> Array[String] {
  [
    "/usr/bin/prlimit", "--cpu=35", "--fsize=67108864", "--nofile=512", "--core=0",
    "--", "/usr/bin/bwrap", "--unshare-all", "--unshare-user", "--disable-userns",
    "--die-with-parent", "--new-session", "--clearenv", "--ro-bind", "/usr", "/usr",
    "--symlink", "usr/bin", "/bin", "--symlink", "usr/lib", "/lib", "--symlink",
    "usr/lib64", "/lib64", "--proc", "/proc", "--dev", "/dev", "--size", "536870912",
    "--tmpfs", "/tmp", "--setenv", "HOME", "/tmp", "--setenv", "LANG", "C.UTF-8",
    "--setenv", "NO_COLOR", "1",
  ]
}

///|
fn sandbox(moon : String) -> Array[String] {
  let home = @path.Path(moon).dirname().dirname().to_string()
  [
    ..isolation(),
    "--ro-bind",
    home + "/bin",
    "/moon/bin",
    "--ro-bind",
    home + "/lib",
    "/moon/lib",
    "--setenv",
    "PATH",
    "/tools:/moon/bin:/usr/bin",
    "--setenv",
    "MOON_HOME",
    "/moon",
  ]
}

///|
let unpack =
  #|set -eu
  #|mkdir bin
  #|for m in prettyprinter lexer xml; do unzip -q "/input/$m.zip" -d "$m"; done
  #|mkdir moon_config
  #|unzip -q /input/moon_config.zip -d moon_config/app
  #|cp -r lexer moon_config/lexer
  #|echo 'members = ["app","lexer"]' >moon_config/moon.work

///|
/// Only the pinned generator uses its published, already generated sources.
/// The lexer itself still runs its actual dev_build rule, via the offline shim.
let build_generator =
  #|set -eu
  #|mkdir /tmp/bootstrap
  #|cd /tmp/bootstrap
  #|unzip -q /input/yacc.zip -d yacc
  #|unzip -q /input/async.zip -d async
  #|echo 'members = ["yacc","async"]' >moon.work
  #|find yacc -name moon.pkg -exec sed -i -e '/^dev_build(.*)$/d' -e '/^dev_build($/,/^)/d' {} +
  #|cd yacc
  #|moon build . --target wasm --frozen
  #|cp ../_build/wasm/debug/build/moonbitlang/yacc/yacc.wasm /output/
  #|cat >/output/moonx <<'SH'
  #|#!/bin/bash
  #|set -eu
  #|[ "$1" = moonbitlang/yacc@0.7.26 ] || exit 2
  #|shift
  #|read -r begin _ </proc/uptime
  #|status=0
  #|moonrun /tools/yacc.wasm -- "$@" || status=$?
  #|read -r end _ </proc/uptime
  #|echo "$(( (10#${end/./} - 10#${begin/./}) * 10 ))" >>/tmp/yacc.ms
  #|exit "$status"
  #|SH
  #|cat >/output/stage <<'SH'
  #|#!/bin/sh
  #|status=0
  #|"$@" || status=$?
  #|if [ -f /tmp/yacc.ms ]; then
  #|  while read -r ms; do printf 'cake-eval:yacc-ms=%s\n' "$ms" >&2; done </tmp/yacc.ms
  #|fi
  #|exit "$status"
  #|SH
  #|chmod +x /output/moonx /output/stage
