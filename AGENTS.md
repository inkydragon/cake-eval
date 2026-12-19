# CakeEval

- Use `CakeEval` for display and `cake-eval` for lowercase project names.
- Keep one MoonBit Native module. The CLI in `src/cmd/cake-eval/` depends on
  the library in `src/`. Keep execution and classification separate.
  Reports consume structured results only.
- Record acquisition and dependencies per module. Attribute build and test
  results to packages only when supported by evidence. Preserve unknowns.
- Use controlled examples. Do not execute unfamiliar code without isolation.
- Before committing, run `moon fmt --check`, `moon check --deny-warn`,
  `moon build`, `moon test` and `moon info`. Review the staged diff.
- Keep commits focused. Use concise English messages such as
  `test(eval): cover skipped tests`. Track generated interfaces, exclude
  dashboards, result files, logs and build artifacts.
- Keep `dev` as the read-only prototype baseline. Preserve the independent
  history of `main`. Do not force-push.
