///|
/// Published logs must be strictly smaller than this size in MiB, both
/// before and after redaction. Independent of the raw capture ceiling.
pub const DEFAULT_LOG_MIB = 2

///|
/// Include only failed commands unless the publisher explicitly opts in.
pub const DEFAULT_LOG_MODE = "failed"

///|
/// Advisory wall-time baselines for the four-module demo only. Never
/// change evaluation outcomes or cancel work based on these values.
const COLD_DEMO_MS = 30_000

///|
/// Warm runs reuse existing build trees.
const WARM_DEMO_MS = 10_000

///|
/// Individual modules slower than this threshold qualify for a timing note.
const SLOW_MODULE_MS = 3_000

///|
/// Select whole stages, including their steps. Keep wire names in metadata.
fn log_stage_keys(selection : String?) -> Array[String] raise {
  let kinds : Array[@model.StageKind] = [Install, Build, Test]
  let keys = kinds.map(k => k.key())
  guard selection is Some(csv) else { return keys }
  let selected = csv.split(",").map(s => s.trim().to_owned()).collect()
  guard selected.all(key => keys.contains(key)) && !selected.is_empty() else {
    fail("--log-stages expects a comma-separated list of install,build,test")
  }
  keys.filter(key => selected.contains(key))
}

///|
fn excluded_log_reasons(
  mode : String,
  include_incompatible : Bool,
) -> Array[String] {
  if mode != "failed" || include_incompatible {
    return []
  }
  let reasons : Array[@model.FailureCode] = [
    UnsupportedManifest,
    UnsupportedBackend,
  ]
  reasons.map(code => code.key())
}

///|
/// A command log may belong to a parent whose diagnosis lives on a step.
/// Keep shared logs when any failed step has an unknown or unrelated cause.
fn Stage::excluded(self : Stage, codes : Array[String]) -> Bool {
  if self.reason is Some(reason) {
    return codes.contains(reason.code)
  }
  let failed = self.steps.unwrap_or([]).filter(s => s.status == "failed")
  !failed.is_empty() && failed.all(s => s.excluded(codes))
}
