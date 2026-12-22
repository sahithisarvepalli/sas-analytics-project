# Output Contract

What a SAS OnDemand run hands back to this repo, and what CI checks.

## Now

| Path | Written by | CI check |
| --- | --- | --- |
| `results/logs/tests/test_fetch_macros.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/tests/test_staging.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/src/pipeline/run_pipeline.log` | `save_logs.sas` | `ci/check_sas_logs.py` |

All three logs are required. [quality-checks.md](quality-checks.md) lists what CI fails on.
`save_logs.sas` starts each log with the commit, the SAS release and the SHA-256 of every source
file, and ends it with an `END` line.

`run_pipeline.log` must have one line per file and end with `DONE`:

```text
NOTE: [fetch_kaggle_data] PASS client_a: insurance.csv rows=1338 sha256=<64 characters>
NOTE: [fetch_kaggle_data] PASS client_b: healthcare_dataset.csv rows=55500 sha256=<64 characters>
NOTE: [load_staging] PASS client_a: claims=1338 members=1338 providers=1 paid_total=17755825.19
NOTE: [load_staging] PASS client_b: claims=55500 members=55500 providers=1 paid_total=1417432041.95
NOTE: [run_pipeline] DONE. All steps passed for RUN_DATE=<date>.
```

## Planned

KPI files go to `results/data/<client_id>/` with the same columns as the Python project. For
`client_b` only summaries and the top 10 hospitals are committed; the hospital-level tables stay
in SAS OnDemand. The pipeline must log one line for each committed file, which CI compares with
the file:

```text
NOTE: [export_results] OUTPUT results/data/client_a/<file>.csv rows=<n> sha256=<64 characters>
```

The columns and tolerances are added here with the program that writes them.
