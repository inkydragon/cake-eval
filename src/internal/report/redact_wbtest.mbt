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
  let page = render(
    { ..r.header(run), packages: [r.target(run.packages[0])], },
    "",
    full=summarize(run),
  )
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
