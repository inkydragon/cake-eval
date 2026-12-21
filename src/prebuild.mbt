///|
/// A nested observation, not another command. The parent owns time and logs.
#derive(@json.FromJson, @json.ToJson)
pub struct Prebuild {
  status : String
}

///|
/// Moon can run generators during both normal and test compilation.
/// Never infer a success from a start event or from a cached build.
fn prebuild_observation(
  stderr : String,
  code : Int32,
  timed : Bool,
) -> Prebuild? {
  let mut started = 0
  let mut succeeded = 0
  for line in stderr.split("\n") {
    let s = line.trim()
    if code != 0 &&
      s.has_prefix("Error: failed to run script ") &&
      s.contains("(prebuild)") {
      return Some({ status: "failed", })
    }
    if !s.contains("@RunPrebuild_") {
      continue
    }
    if s.contains("n2::work:") {
      if s.contains("build failed buildid=") && code != 0 {
        return Some({ status: "failed", })
      } else if s.contains("executing build buildid=") {
        started += 1
      } else if s.contains("build succeeded buildid=") {
        succeeded += 1
      }
    } else if code != 0 && s.contains(": input ") && s.has_suffix(" missing") {
      return Some({ status: "failed", })
    }
  }
  if started > succeeded {
    Some({ status: "unknown", })
  } else if succeeded > 0 || (timed && code == 0) {
    Some({ status: "passed", })
  } else {
    None
  }
}
