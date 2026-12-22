///|
fn prebuild_reason(stderr : String) -> FailureReason {
  for line in stderr.split("\n") {
    let s = line.trim()
    if s.strip_prefix("cake-eval:unsupported-moonx=") is Some(tool) {
      return @records.reason(
        UnsupportedTool,
        source=LogPattern,
        subject=tool.to_owned(),
      )
    }
    for suffix in [": not found", ": command not found"] {
      if s.strip_suffix(suffix) is Some(prefix) && prefix.contains(": ") {
        let fields = prefix.split(": ").collect()
        let tool = fields[fields.length() - 1]
        if valid_token(tool) {
          return @records.reason(
            MissingTool,
            source=LogPattern,
            subject=tool.to_owned(),
          )
        }
      }
    }
    if s.contains("@RunPrebuild_") &&
      s.split_once(": input ") is Some((_, rest)) &&
      rest.strip_suffix(" missing") is Some(file) {
      return @records.reason(
        MissingInput,
        source=LogPattern,
        subject=file.to_owned(),
      )
    }
    if s.strip_prefix("Failed to resolve registry dependency `") is Some(rest) &&
      rest.split_once("`") is Some((dep, _)) {
      return @records.reason(
        DependencyError,
        source=LogPattern,
        subject=dep.to_owned(),
      )
    }
  }
  @records.reason(PrebuildError, source=MoonAction)
}

///|
/// Decode moon tree failures without changing the raw command log. Match a
/// complete member path so m1 cannot accidentally identify m11.
fn workspace_diagnosis(
  raw : String,
  members : Array[String],
) -> (String, FailureReason?) {
  let parsed = @json.parse(raw) catch { _ => Json::null() }
  let message = match parsed {
    { "status": "failure", "error": String(error), .. } => error
    _ => raw
  }
  for i, archive in members {
    let dir = "/work/m\{i}"
    if message.contains(dir + "/moon.mod`") ||
      message.contains(dir + "/moon.mod.json`") ||
      message.contains("`moon.mod.json` at '" + dir + "'") {
      let role = if i == 0 { "目标" } else { "依赖" }
      let code : @model.FailureCode = if message.contains(
          "is no longer supported",
        ) {
        UnsupportedManifest
      } else {
        ManifestError
      }
      let reason = @records.reason(code, source=LogPattern, subject=archive)
      let reason = if archive.split_once("@") is Some((name, version)) {
        {
          ..reason,
          module_name: Some(name.to_owned()),
          version: Some(version.to_owned()),
        }
      } else {
        reason
      }
      return (role + " " + archive + " · " + message, Some(reason))
    }
  }
  (message, None)
}
