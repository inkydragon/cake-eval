# Remove the unsupported `exclude` field from kawaz/grapheme

`kawaz/grapheme@0.10.4` still uses `options(exclude: ...)` in `moon.mod`. After [moon#2590](https://github.com/moonbitlang/moon/pull/2590), Moon 0.1.20261207 rejected this field in workspace members. This blocked 9 downstream evaluations, including [`marianoguerra/tutuca@0.57.1`](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-105), because CakeEval loads dependencies as workspace members.

[moon#2818](https://github.com/moonbitlang/moon/pull/2818) later made `exclude` an unknown option. It no longer filters the published files.

Replace the `options` block with `source = "src"` and add this root `.moonignore`. It [overrides the sibling `.gitignore`](https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html), so the list keeps the build and coverage rules. The `/tools/` rule also covers `tools/data/`.

```gitignore
_build/
_coverage/
/docs/
/tools/
/.unicode-version
/justfile
/CHANGELOG.md
**/*_test.mbt
**/*_wbtest.mbt
**/*_wbbench.mbt
```

With these changes, `moon package --list` on a reconstructed source tree listed the same 10 paths as the published 0.10.4 archive.

> Found by [CakeEval](https://github.com/inkydragon/cake-eval) · [AllCakes report](https://cyhan.dev/cake-eval-reports/reports/2026-12-21T162644656Z-allcakes/index.html#target-104)
