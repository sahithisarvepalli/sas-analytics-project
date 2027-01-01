# CLAUDE.md

SAS pipeline for insurance claims analytics. SAS OnDemand for Academics runs it; CI has no SAS and
only checks what comes back.

## Where Things Go

| Path | Holds | Rule |
| --- | --- | --- |
| `config/` | `datasets.csv`: one row per client; `source_files.csv`: its files; `column_map.csv`: source column to common column; `value_map.csv`: codes to labels | Settings that change per client go here, not in code |
| `src/pipeline/` | Pipeline programs | Named by intent; run order lives only in `run_pipeline.sas` |
| `src/macros/` | One macro per file | File name equals macro name; include it in `pipeline_config.sas` |
| `tests/` | SAS tests `test_<what>.sas` | PASS NOTE or FAIL ERROR line per case; no network, no Kaggle data |
| `ondemand/` | What `make sas-login`, `sas-check` and `sas-run` run, and the SAS Studio programs for running by hand | `save_logs.sas` lists what runs; add each new test there |
| `.devcontainer/` | VS Code dev container | Installs what the `make` targets need, nothing else |
| `results/logs/` | Saved SAS OnDemand logs | `results/logs/<program path>.log` |
| `data/` | Source files and SAS datasets | Git-ignored; CI fails if anything in it is committed |
| `ci/` | Python checks, the release notes, and one short test of the log and privacy checks | Standard library only; never recalculates a KPI. No client data and no list of SAS programs |
| `ci/render/` | Draws `results/data/` as the site and workbooks | Only formats and draws; no calculations. `site/` is never committed |

## SAS First

SAS is the primary language. All data loading and business logic is SAS. Python is only for
tooling: running SAS through SASPy, CI checks, linting and charts.

## Tests

Test edge cases and real regressions. Skip tests that restate the code, repeat another case or only
raise coverage.

## SAS Rules

- Find the repo with `%sysget(PROJECT_ROOT)` and the home folder with `%sysget(HOME)`. Never
  hardcode either.
- Every `.sas` file starts with `Purpose:`, `Inputs:`, `Outputs:`, `Usage:`.
- Report a failure with `%pipeline_fail`, not `%abort`, so the saved log is closed properly.
- Declare each `ERROR:`, `WARNING:` or failing `NOTE:` a program triggers on purpose with
  `EXPECT-LOG:`. `docs/quality-checks.md` lists the notes.
- After changing SAS code or `config/`, CI stays red until Kris runs `make sas-run`.
- Mark techniques worth remembering with `/* REMEMBER: ... */`.
- Never write or edit a `.log`. Kris runs the program in SAS OnDemand.
- A SAS login never goes in the repo, GitHub or CI. Only Kris runs `make sas-run`.
- Never print a login. Macro tracing stays off around the Kaggle step.

## Git and PRs

- Branch from `main`: `feat/`, `fix/`, `refactor/` or `docs/` plus a short topic.
- Rebase on `main` to update a branch; never merge `main` into it.
- Commit subjects follow Conventional Commits: `feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `ci:`.
  PR titles do too: they become the release notes and set the version. No AI attribution in commits
  or PRs.
- State what the SAS code does, for example "rounds amounts to cents per row and derives birth date
  from age". Do not refer to `insurance-analytics-project` or "the Python project"; the README
  credits it once.
- Never push to `main`; Kris reviews and merges.
- Hand over when `make lint test validate` and CI are green.

## Public Repo

No employer or client names, code or data; no personal notes.
