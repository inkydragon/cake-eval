///|
test "archive downloads escape the SemVer build separator at the HTTP boundary" {
  let spec = "bzy-debug/hello@0.1.20240510+81e045f4e"
  let (name, version) = module_spec(spec)
  let archive : Archive = {
    name,
    version: version.unwrap(),
    checksum: "0".repeat(64),
  }
  let path = "/user/\{archive.name}/\{archive.version}.zip"
  assert_eq(
    transfer(path).logical().last().unwrap(),
    @policy.DOWNLOAD_ROOT + "/user/bzy-debug/hello/0.1.20240510%2B81e045f4e.zip",
  )
  assert_eq(archive.spec(), spec)
  let ordinary = "/user/demo/lib_name/1.2.3-rc.1.zip"
  assert_eq(
    transfer(ordinary).logical().last().unwrap(),
    @policy.DOWNLOAD_ROOT + ordinary,
  )
}

///|
test "prebuilt tools and checksums use the same escaped version" {
  let tool = @plan.request("demo/tool/cmd/gen@1.2.3-rc.1+build.42")
  let path = tool.asset(tool.version.unwrap())
  let url = @policy.DOWNLOAD_ROOT +
    "/prebuild/demo/tool@1.2.3-rc.1%2Bbuild.42/cmd/gen/gen.wasm"
  assert_eq(transfer(path).logical().last().unwrap(), url)
  assert_eq(
    transfer(path + ".sha256", report_status=true).logical().last().unwrap(),
    url + ".sha256",
  )
}
