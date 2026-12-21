///|
priv struct Overview {
  total : Int32
  real : Int32
  real_passed : Int32
  synthetic : Int32
  counts : Map[String, Int32]
  context : String
  headline : String
}

///|
/// Each input contributes once to the outcome counts. Test counts are a
/// different unit and must not mix fixture assertions with real module tests.
fn summarize(run : Run) -> Overview {
  let counts = Map([])
  let mut real = 0
  let mut synthetic = 0
  let mut real_passed = 0
  let mut real_failed = 0
  let mut passed = 0
  let mut failed = 0
  let mut skipped = 0
  let mut unsupported = 0
  let mut missing = 0
  for p in run.packages {
    let key = report_category(p.outcome)
    counts[key] = counts.get(key).unwrap_or(0) + 1
    match origin(p, run.source) {
      "community" => {
        real += 1
        if key == "passed" {
          real_passed += 1
        }
        if key == "failed" {
          real_failed += 1
        }
        if p.tests is Some(c) {
          passed += c.passed
          failed += c.failed
          skipped += c.skipped
          unsupported += c.unsupported.unwrap_or(0)
        } else {
          missing += 1
        }
      }
      "synthetic" => synthetic += 1
      _ => ()
    }
  }
  let context = if real + synthetic != run.packages.length() {
    "部分来源未验证"
  } else if real == 0 {
    "受控样例实测"
  } else if synthetic == 0 {
    "\{real} 个真实模块"
  } else {
    "\{real} 个真实模块 · \{synthetic} 个合成样例"
  }
  let headline = if real == 0 {
    "本次 \{counts.get("failed").unwrap_or(0)} 个失败。"
  } else {
    let extra = if unsupported > 0 { "、\{unsupported} 不支持" } else { "" }
    let tests = if missing == 0 {
      "真实模块共 \{passed+failed+skipped+unsupported} 条测试，\{passed} 通过、\{failed} 失败、\{skipped} 跳过\{extra}。"
    } else if missing < real {
      "已统计 \{real-missing} 个模块，\{passed} 通过、\{failed} 失败、\{skipped} 跳过\{extra}。另有 \{missing} 个模块缺少测试计数。"
    } else {
      "\{missing} 个真实模块缺少测试计数。"
    }
    let issue = if real_failed > 0 {
      "\{real_failed} 个真实模块评测失败。"
    } else {
      ""
    }
    let note = if synthetic > 0 {
      "合成样例包含预设故障。"
    } else {
      ""
    }
    issue + tests + note
  }
  {
    total: run.packages.length(),
    real,
    real_passed,
    synthetic,
    counts,
    context,
    headline,
  }
}

///|
/// Preserve contradictions and unclassified outcomes for manual review.
fn issue(p : Package) -> Bool {
  if p.stages.any(s => s.status == "failed") {
    return true
  }
  match category(p.outcome) {
    "passed" | "no_tests" | "skipped" => false
    _ => true
  }
}
