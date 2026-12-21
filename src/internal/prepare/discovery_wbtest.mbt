///|
test "discover literal tools without binding to a particular module or release" {
  let text =
    #|command: "moonx a/b@1.2.3 --input"
    #|{"command":"moonx a/b@1.2.3 --x"}
    #|  // command: "moonx a/b@9.9.9 --x"
    #|command: "moonx a/b/c"
    #|command: "moonx ./local.mbtx"
    #|command: "moonx tools/generate.mbtx"
    #|postcommand: "moonx not/a-tool"
    #|description: "moonx not/a-tool"
    #|command: "moonx a/b/../c"
    #|command: "moonx a/b@1.2.3;echo bad"
  let tools = discover(text)
  assert_eq(tools.map(t => t.raw), ["a/b@1.2.3", "a/b/c"])
  assert_eq(tools[1].asset("1.0.0"), "/prebuild/a/b@1.0.0/c/c.wasm")
  let t : @plan.Tool = {
    requested: tools[0].raw,
    version: "1.2.4",
    checksum: "0".repeat(64),
  }
  assert_true((Some(t.validate()) catch { _ => None }) is None)
}
