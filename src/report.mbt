///|
/// Rebuild `out/index.html` from a saved `results.json` without running MoonBit.
/// Links are relative to the original logs. Moving just the HTML breaks them.
pub async fn report(input : String, out~ : String) -> Unit {
  @report.report(input, out~)
}
