# CakeEval

## General guidelines

- Do not execute untrusted packages without isolation.
- Keep documentation close to the code through inline comments, doc tests,
  or CLI help. Keep standalone docs brief and focus on stable material that
  needs human review, such as API specifications and overall architecture.
- Run relevant checks and tests before committing.
- Keep commits focused. Follow Conventional Commits with a concise English
  summary, e.g. `docs(agents): simplify project guidelines`.

## Project conventions

- Prefer MoonBit and its standard library.
- Commit generated `.mbti` files with public API changes.
- Use `CakeEval` for display and `cake-eval` for lowercase project names.
