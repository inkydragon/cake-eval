///|
/// Parse a complete n2 event only. A started action has no final status yet.
fn actions(text : String) -> Array[@model.Action] {
  let seen : Map[String, @model.Action] = Map([])
  for line in text.split("\n") {
    guard line.split_once("n2::work:") is Some((_, event)) &&
      event.split_once(" buildid=") is Some((msg, fields)) &&
      fields.split_once(" location=") is Some((id, rest)) &&
      id.has_prefix("BuildId(") &&
      id.has_suffix(")") &&
      rest.split(" ").next() is Some(loc) else {
      continue
    }
    let status : @model.Status = if msg.has_suffix(": build failed") {
      Failed
    } else if msg.has_suffix(": build succeeded") {
      Passed
    } else if msg.has_suffix(": executing build") {
      Unknown
    } else {
      continue
    }
    let raw_id = loc.to_owned()
    let parts = loc.split(":").collect()[0].split("@").collect()
    guard parts.length() >= 2 else { continue }
    let token = parts[parts.length() - 1]
    fn numbered(prefix : String) -> Bool {
      token.strip_prefix(prefix) is Some(n) &&
      !n.is_empty() &&
      n.iter().all(c => c >= '0' && c <= '9')
    }
    let kind = if numbered("RunPrebuild_") {
      @model.MoonActionKind::RunPrebuild
    } else if numbered("BuildCStub_") {
      @model.MoonActionKind::BuildCStub
    } else {
      @model.MoonActionKind::parse(token.to_owned())
    }
    let key = id.to_owned() + " " + raw_id
    seen[key] = {
      raw_id,
      kind,
      package_name: Some(parts[0].to_owned()),
      target: if parts.length() == 3 {
        Some(@model.MoonTargetKind::parse(parts[1].to_owned()))
      } else {
        None
      },
      status,
      elapsed_ms: None,
      exit_code: None,
      diagnosis: None,
    }
  }
  seen.values().collect()
}

///|
fn group(
  stage : @model.StageKind,
  kind : @model.MoonActionKind,
) -> @model.StepKind? {
  match kind {
    RunPrebuild => Some(Prebuild)
    BuildCore | BuildCStub | CompileGeneratedC => Some(Compile)
    GenerateTestInfo | GenerateTestDriver if stage == Test => Some(Compile)
    LinkCore | LinkWasmObjects | MakeExecutable =>
      if stage == Test {
        Some(Compile)
      } else {
        Some(Link)
      }
    _ => None
  }
}

///|
fn compiler_reason(text : String) -> FailureReason {
  let base = @records.reason(CompilerDiagnostic, source=MoonDiagnostic)
  for line in text.split("\n") {
    if !line.trim().has_prefix("{") {
      continue
    }
    let j = @json.parse(line) catch { _ => continue }
    if j
      is {
        "$message_type": "diagnostic",
        "level": "error",
        "path": String(file),
        "loc": String(location),
        "message": String(_),
        ..
      } {
      return {
        ..base,
        file: Some(file),
        location: Some(location),
        error_code: if j is { "error_code": Number(n, ..), .. } {
          Some(n.to_int())
        } else {
          None
        },
      }
    }
  }
  base
}
