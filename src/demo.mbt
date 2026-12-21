///|
/// Prepare the pinned offline demonstration cache with the chosen toolchain.
pub async fn prepare(cache~ : String, toolchain~ : String) -> Unit {
  @fixtures.prepare(cache~, toolchain~)
}

///|
using @fixtures {community, bootstrap, community_targets, type Prepared}
