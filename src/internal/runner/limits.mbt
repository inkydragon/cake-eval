///|
/// Durations and remaining budgets must survive host wall-clock adjustments.
/// The core benchmark clock returns microseconds.
pub fn elapsed_ms(start : @bench.Timestamp) -> Int32 {
  (@bench.monotonic_clock_end(start) / 1000.0).to_int()
}

///|
/// A shared wall-clock budget for sequential commands, including stage overhead.
pub struct Budget {
  priv started : @bench.Timestamp
  priv ms : Int32
}

///|
pub fn budget(ms : Int32) -> Budget {
  { started: @bench.monotonic_clock_start(), ms, }
}

///|
pub fn Budget::remaining(self : Budget) -> Int32 {
  (self.ms - elapsed_ms(self.started)).max(0)
}
