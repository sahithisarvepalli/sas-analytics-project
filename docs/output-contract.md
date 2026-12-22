# Output Contract

What a SAS OnDemand run hands back to this repo, and what CI checks.

## Now

| Path | Written by | CI check |
| --- | --- | --- |
| `results/logs/tests/test_fetch_macros.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/src/pipeline/run_pipeline.log` | `save_logs.sas` | `ci/check_sas_logs.py` |

The log check fails on an `ERROR:` or `WARNING:` line the program does not declare with
`EXPECT-LOG:`, a log older than the code it ran, a SAS OnDemand user ID, or a login.

`run_pipeline.log` must have one line per file and end with `DONE`:

```text
NOTE: [fetch_kaggle_data] PASS client_a: insurance.csv rows=1338 sha256=<64 characters>
NOTE: [fetch_kaggle_data] PASS client_b: healthcare_dataset.csv rows=55500 sha256=<64 characters>
NOTE: [run_pipeline] DONE. All steps passed for RUN_DATE=<date>.
```

## Planned

KPI files go to `results/data/<client_id>/` with the same columns as the Python project. For
`client_b` only summaries and the top 10 hospitals are committed; the hospital-level tables stay
in SAS OnDemand. The columns and tolerances are added here with the program that writes them.
