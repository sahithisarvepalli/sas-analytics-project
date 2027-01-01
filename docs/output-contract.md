# Output Contract

What a SAS OnDemand run hands back to this repo, and what CI checks.

## Files

| Path | Written by | CI check |
| --- | --- | --- |
| `results/logs/tests/test_fetch_macros.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/tests/test_staging.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/tests/test_kpi_tables.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/tests/test_star_schema.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/tests/test_high_cost_model.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/logs/src/pipeline/run_pipeline.log` | `save_logs.sas` | `ci/check_sas_logs.py` |
| `results/data/<client_id>/*.csv` | `export_results.sas` | `ci/check_sas_logs.py` |

All logs are required. [quality-checks.md](quality-checks.md) lists what CI fails on.
`save_logs.sas` starts each log with the commit, the SAS release and the SHA-256 of every source
file, and ends it with an `END` line.

`run_pipeline.log` must have one line per file and end with `DONE`:

```text
NOTE: [fetch_kaggle_data] PASS client_a: insurance.csv rows=1338 sha256=<64 characters>
NOTE: [fetch_kaggle_data] PASS client_b: healthcare_dataset.csv rows=55500 sha256=<64 characters>
NOTE: [fetch_kaggle_data] PASS client_c: <each of its three files> rows=<n> sha256=<64 characters>
NOTE: [load_staging] PASS client_a: claims=1338 members=1338 providers=1 paid_total=17755825.19 repeated_rows=<n> ...
NOTE: [load_staging] PASS client_b: claims=55500 members=55500 providers=1 paid_total=1417432041.95 repeated_rows=<n> ...
NOTE: [load_staging] PASS client_c: claims=558211 members=138556 providers=5410 paid_total=556543140.00 repeated_rows=<n> ...
NOTE: [run_pipeline] DONE. All steps passed for RUN_DATE=<date>.
```

## Result Files

| File | Columns | Committed for |
| --- | --- | --- |
| `kpis.csv` | `age_band`, `member_region`, `in_network`, `claims`, `paid_total`, `paid_avg` | `region_detail` = `all`; `in_network` only with network status |
| `monthly.csv` | `month`, `member_region`, `in_network`, `claims`, `paid_total` | `region_detail` = `all`, with a service date; `in_network` only with network status |
| `paid_to_billed.csv` | `member_region`, `in_network`, `claims`, `billed_total`, `allowed_total`, `paid_total`, `paid_to_billed_pct`, `allowed_ratio_pct` | `region_detail` = `all`, with a billed amount: none now |
| `network_summary.csv` | `in_network`, `claims`, `paid_total`, `paid_avg`, `utilization_pct` | Clients with network status: none now |
| `diagnosis_summary.csv` | `diagnosis_code`, `claims`, `paid_total`, `paid_avg`, `billed_total` | Clients with a diagnosis code |
| `provider_summary.csv` | `provider_id`, `claims`, `paid_total`, `paid_avg` | Clients with a provider ID |
| `setting_summary.csv` | `place_of_service`, `claims`, `paid_total`, `paid_avg`, `claims_pct`, `paid_pct` | Clients with a place of service |
| `condition_summary.csv` | `condition`, `claims`, `paid_total`, `member_avg` | Clients with conditions, now `client_c` |
| `dash_headline.csv` | `claims`, `paid_total`, `paid_avg` | Every client |
| `dash_monthly.csv` | `month`, `claims`, `paid_total` | Clients with a service date |
| `dash_region_network.csv` | `member_region`, `in_network`, `claims`, `paid_total` | Every client, top 10 regions; `in_network` only with network status |
| `dash_paid_to_billed_region.csv` | `member_region`, `claims`, `billed_total`, `allowed_total`, `paid_total`, `paid_to_billed_pct` | Clients with a billed amount: none now |
| `model_evaluation.csv` | `verdict`, `claims`, `train_members`, `test_members`, `sensitivity_pct`, `specificity_pct`, `auc` | Every client, one row |

The `dash_` files feed the charts, so CI never has to sum anything. The top 10 regions are
those with the highest paid total.

- `member_avg` is the paid total per member. A member with two conditions counts in both, so the rows of
  `condition_summary.csv` overlap. `All members` is there to compare with.
- `verdict` is `Close to guessing` when `auc` is under 0.6, and empty otherwise. Accuracy is not
  published: only 10% of members are high-cost, so flagging nobody is already 90% accurate.
- `month` is the first day of the month, `YYYY-MM-DD`. `in_network` is `True` or `False`.
- Totals and percentages have two decimals, averages six, `auc` four. A missing value is an empty field.
- A group of fewer than 11 members is left out, and so is the next smallest when the total would give the
  hidden one away. A file with nothing left is not written. The log says how many rows are left out.
- A column made from a common column that the client's files lack, such as `in_network` or
  `billed_total`, holds only its default, so it is left out. A file about such a column, such as
  `diagnosis_summary.csv` for a client with no diagnosis code, is not written.
  `ci/check_repo_guardrails.py` fails a committed file that still has one.
- The files hold no run date, so a run on unchanged data leaves them unchanged.

The log has one line for each file, which CI compares with the file:

```text
NOTE: [export_results] OUTPUT results/data/client_a/kpis.csv rows=<n> sha256=<64 characters>
```
