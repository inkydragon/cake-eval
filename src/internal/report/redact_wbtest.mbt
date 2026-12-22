///|
test "redact paths and reject secrets, binary data and host wrappers" {
  let r : Redactor = {
    paths: [("/home/a/.moon", "$MOON_HOME"), ("/home/a", "$HOME")],
  }
  assert_eq(
    r.field("/home/a/.moon/bin/moon /home/a/file"),
    "$MOON_HOME/bin/moon $HOME/file",
  )
  assert_eq(
    r.log(b"[sandbox]\n/usr/bin/bwrap --ro-bind /home/a\n[stdout]\n/work/m0/x"),
    Some("[stdout]\n/work/m0/x"),
  )
  for
    value in [
      "Authorization: Basic xyz", "GITHUB_TOKEN=abc", "https://a:b@host/x", "-----BEGIN RSA PRIVATE KEY-----",
      "{\"password\": \"abc\"}", "/home/other/private", "a\u0000b",
    ] {
    assert_true(r.log(@utf8.encode(value)) is None)
  }
  assert_true(r.log(b"\xff") is None)
}

///|
async test "public projections omit commands, paths and unapproved log links" {
  let r = redactor(@fs.realpath("."))
  let run = view_fixture(
    (
      #|{"source":"community","toolchain":"token=bad","backend":"wasm-gc","started_ms":"1","packages":[{"name":"x","outcome":"build_error","path":"/home/foreign/x","stages":[{"name":"build","status":"failed","command":["--setenv","secret"],"diagnosis":"password=secret","log":"logs/secret.log"}]}]}
    ),
  )
  let site = publication({
    ..r.header(run),
    packages: [r.target(run.packages[0])],
  })
  let page = site.targets + site.chunks.join("")
  assert_false(r.rejects(page))
  assert_false(page.contains("secret") || page.contains("/home/foreign"))
}

///|
test "retain compiler messages without leaking source excerpts" {
  let r : Redactor = { paths: [], }
  let diagnostic =
    #|{"$message_type":"diagnostic","message":"unknown symbol","path":"src/file","level":"error","loc":"3:2","context":"fn check(token : String) { secret }"}
  assert_eq(
    r.log(@utf8.encode(diagnostic)),
    Some("error src/file:3:2 unknown symbol"),
  )
  assert_true(
    r.log(
      @utf8.encode(diagnostic.replace(old="unknown symbol", new="password=xyz")),
    )
    is None,
  )
}

///|
test "published n2 tasks retain only compact failures alongside diagnostics" {
  let r : Redactor = { paths: [], }
  let prefix = "2026-12-22T00:10:44.146970Z  INFO work.run:work.run_with_logger: n2::work:774: "
  let fields = " buildid=BuildId(5) location=org/pkg@Source@BuildCore:0 parallelism=32"
  let diagnostic =
    #|{"$message_type":"diagnostic","message":"unknown symbol","path":"src/file","level":"error","loc":"3:2"}
  let log = [
    "[stdout]",
    "INFO custom test",
    "[stderr]",
    prefix + "executing build" + fields,
    prefix + "build succeeded" + fields,
    prefix + "build up to date, skipping buildid=BuildId(247) parallelism=32",
    diagnostic,
    prefix + "build failed" + fields,
    "",
  ].join("\n")
  assert_eq(
    r.log(@utf8.encode(log)),
    Some(
      "[stdout]\nINFO custom test\n[stderr]\nerror src/file:3:2 unknown symbol\n[build failed] org/pkg@Source@BuildCore:0\n",
    ),
  )
  for
    line in [
      prefix + "unknown action" + fields,
      prefix + "executing build buildid=BuildId(1)",
      "note: " + prefix + "build failed" + fields,
      "INFO work.run:work.run_with_logger: user output",
    ] {
    assert_eq(r.log(@utf8.encode(line)), Some(line))
  }
  assert_eq(
    r.log(
      b"INFO n2::work:841: build failed buildid=BuildId(1) location=a/b@RunPrebuild_0:0",
    ),
    Some("[build failed] a/b@RunPrebuild_0:0"),
  )
  assert_true(
    r.log(@utf8.encode(prefix + "build succeeded" + fields + " token=secret"))
    is None,
  )
}
