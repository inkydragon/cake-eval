# [Consistency Review] `@json.parse` accepts input deeper than the explicit `max_nesting_depth`

**Current behaviors**

Passing `max_nesting_depth=32` to `@json.parse` still compiles with a deprecation warning. A JSON value containing 33 nested arrays now parses successfully. The [previous implementation](https://github.com/moonbitlang/core/commit/89328a2bbc517894276855435165b78fe2336c2c) raised `DepthLimitExceeded` for the same input.

[moonbitlang/core#4897](https://github.com/moonbitlang/core/pull/4897) intentionally changed the parameter to control when the parser switches to an explicit stack. The name still suggests an upper bound on accepted input, and the warning does not explain the change.

In an empty directory with MoonBit installed, run:

```sh
echo 'name = "repro/depth"' > moon.mod
echo 'import { "moonbitlang/core/json" }' > moon.pkg
cat > depth.mbt <<'MBT'
test "explicit JSON depth budget" {
  for limit in [24, 32, 64, 128] {
    let input = "[".repeat(limit + 1) + "0" + "]".repeat(limit + 1)
    let accepted = try {
      ignore(@json.parse(input, max_nesting_depth=limit))
      true
    } catch {
      _ => false
    }
    println("limit=\{limit} accepted=\{accepted}")
  }
}
MBT
moon test --target wasm-gc --frozen
```

The test prints the result of each probe. On this toolchain the diagnostic reads `Warning (deprecated):` with no migration guidance.

```text
limit=24 accepted=true
limit=32 accepted=true
limit=64 accepted=true
limit=128 accepted=true
```

Tested on Linux x86_64, wasm-gc, moon 0.1.20261207 (454d7df), moonc and core 1.0.0-rc2+ca74ebe6d.

**Expected behaviors**

An explicit maximum nesting depth should have a predictable effect on which inputs the parser accepts, regardless of when it switches parsing strategies.

If Core is retiring this limit, could the deprecation warning and API documentation state that deeper input is now accepted and explain how callers can preserve their previous validation behavior?

**Justification**

Stack-safe parsing protects the parser itself. Applications may also need to bound the depth of values passed to later processing. For example, one caller now reports `WrongType` for a 33-level input where its test expects `ResourceLimit`.

CakeEval reproduced one failing test in each of eight published modules. Module links open the original AllCakes results. The limit column shows the value each caller passed to `max_nesting_depth`.

| Module | Limit | Test location | Observed behavior |
| --- | ---: | --- | --- |
| [`LMK-ai-nb/tideweave@0.2.5`][target-709] | 24 | `boundary_wbtest.mbt:139` | 30 nested arrays accepted |
| [`xingsiyi/processlens@0.3.0`][target-905] | 32 | `sequence/codec_event_wbtest.mbt:223` | 33 levels no longer yield the expected JSON diagnostic |
| [`haol-05/moon-octagon@0.2.0`][target-951] | 32 | `oracle_wbtest.mbt:218` | 40 levels no longer yield the JSON error code |
| [`Ksuserkqy/moonpasskey_lab@0.1.0`][target-1167] | 32 | `analysis/analysis_test.mbt:215` | 33 levels yield `WrongType` instead of `ResourceLimit` |
| [`cn-cheems/moongraft@0.1.0`][target-936] | 64 | `json_merge_test.mbt:42` | Merge accepts 65 nested arrays |
| [`jhshuai/moonplanwatch@0.5.0`][target-844] | 64 | `planwatch_test.mbt:870` | The test expects rejection, but a plan with 64 nested object/array wrappers passes validation |
| [`HhWw96/moonmmdb@0.9.5`][target-655] | 128 | `src/workflow/workflow_wbtest.mbt:48` | 129 nested arrays accepted |
| [`shen-E/oas-auth-diff@0.14.0`][target-1562] | 128 | `openapi/input_test.mbt:8` | 130 levels reach OpenAPI root type validation |

**Additional downstream impact**

Seven other modules passed their existing test suites. The public AllCakes report lists only failures, so these modules have no report links. We probed each function below with the number `0` wrapped in arrays at three depths (1, the configured limit, and one beyond it). The table shows the last case.

| Module | Function | Limit | Input depth | Observed result |
| --- | --- | ---: | ---: | --- |
| `LMK-ai-nb/tripfrontier@0.1.0` | `document` | 24 | 25 | Returned successfully |
| `f4ah6o/dsh@0.1.28` | `parse_json` | 32 | 33 | Returned successfully |
| `WeiR-h/moonmatbridge@0.1.12` | `bounded_parse` | 64 | 65 | Returned successfully |
| `Novanke/swarmcrate@0.14.4` | `parse_batch_manifest` | 8 | 9 | `expected JSON object` |
| `Novanke/benchkitmap@0.2.3` | `parse_manifest` | 12 | 13 | `manifest must be an object` |
| `Novanke/quireloom@0.2.0` | `parse_job` | 32 | 33 | `expected an object` |
| `CYang-dep/moonosc@0.2.0` | `parse_json` | 136 | 137 | `JSON schema version` |

In all seven cases, JSON parsing accepted the extra level. The first three probes checked only the parsing helper. The other four callers rejected the array during subsequent validation. For example, `swarmcrate` documents a maximum depth of 8, yet a 9-level array reached the root object check.

[target-709]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-709
[target-905]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-905
[target-951]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-951
[target-1167]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-1167
[target-936]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-936
[target-844]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-844
[target-655]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-655
[target-1562]: https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-1562

> Found by [CakeEval](https://github.com/inkydragon/cake-eval)
