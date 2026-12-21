///|
/// The command is identified by Stage.name. The same cause may surface in
/// multiple commands. subject is the affected tool, input or locked module.
#derive(@json.FromJson, @json.ToJson, Eq)
pub struct FailureReason {
  code : String
  subject : String?
}

///|
fn cause(code : String, subject? : String) -> FailureReason {
  { code, subject, }
}

///|
fn prebuild_reason(stderr : String) -> FailureReason {
  for line in stderr.split("\n") {
    let s = line.trim()
    if s.strip_prefix("cake-eval:unsupported-moonx=") is Some(tool) {
      return cause("unsupported_tool", subject=tool.to_owned())
    }
    for suffix in [": not found", ": command not found"] {
      if s.strip_suffix(suffix) is Some(prefix) && prefix.contains(": ") {
        let fields = prefix.split(": ").collect()
        let tool = fields[fields.length() - 1]
        if valid_token(tool) {
          return cause("missing_tool", subject=tool.to_owned())
        }
      }
    }
    if s.contains("@RunPrebuild_") &&
      s.split_once(": input ") is Some((_, rest)) &&
      rest.strip_suffix(" missing") is Some(file) {
      return cause("missing_input", subject=file.to_owned())
    }
    if s.strip_prefix("Failed to resolve registry dependency `") is Some(rest) &&
      rest.split_once("`") is Some((dep, _)) {
      return cause("dependency_error", subject=dep.to_owned())
    }
  }
  cause("prebuild_error")
}

///|
fn command_reason(
  outcome : String,
  prebuild : Prebuild?,
  stderr : String,
) -> FailureReason? {
  if category(outcome) != "failed" {
    return None
  }
  match outcome {
    "execution_error" | "build_error" if prebuild is Some({ status: "failed", }) =>
      Some(prebuild_reason(stderr))
    "compile_error" | "test_compile_error" => Some(cause("compiler_diagnostic"))
    "execution_error" | "build_error" => Some(cause("command_failed"))
    _ => Some(cause(outcome))
  }
}
