///|
/// Classify observed evidence, never the fixture name. The outer error can be
/// dependency resolution even when the inner failure came from ZIP extraction.
fn registry_failure(
  code : Int32,
  text : String,
  requests : Array[String],
) -> (@model.StepKind?, @model.Outcome, String) {
  if code == 0 {
    return (None, Unknown, "命令成功，未观察到预期的失败")
  }
  let cause = text.trim().to_owned()
  if requests.is_empty() {
    return (None, ExecutionError, "未收到包源请求\n" + cause)
  }
  if text.contains("When installing packages") &&
    requests.any(p => p.has_suffix(".zip")) {
    let msg = if text.contains("Invalid zip header") {
      "Invalid zip header"
    } else {
      "When installing packages"
    }
    return (Some(Extract), InstallError, msg + "\n" + cause)
  }
  if text.contains("Failed to read registry dependency") &&
    text.contains("demo/lib@0.1.0") &&
    !requests.any(p => p.has_suffix(".zip")) {
    return (
      Some(Dependencies),
      DependencyError,
      "demo/lib@0.1.0 · Failed to read registry dependency\n" + cause,
    )
  }
  if text.contains("Fetching demo/missing@0.1.0") &&
    text.contains("not found or access denied") {
    return (
      Some(Fetch),
      FetchError,
      "demo/missing@0.1.0 · not found or access denied\n" + cause,
    )
  }
  (
    None,
    AcquireError,
    "获取或安装失败，具体步骤未定位\n" + cause,
  )
}
