# Architecture

SAS does all the data work in SAS OnDemand for Academics. GitHub holds the code, the logs and
the results; GitHub Actions has no SAS, so it only checks them and, later, draws them.

```text
Kaggle ──► SAS OnDemand: run_pipeline.sas ──► your clone ──► GitHub Actions
           data/ stays here                   results/       checks (charts later)
```

`make sas-run` drives this from your computer: it sends the code to SAS OnDemand, brings back the
logs and results, checks them and pushes them. The SAS login stays on your computer.

## Built Now

| Step | Program | What it does |
| --- | --- | --- |
| Settings | `src/pipeline/pipeline_config.sas` | Paths, run date, options; includes the macros |
| Run | `src/pipeline/run_pipeline.sas` | Runs the steps in order; skips the rest after a failure |
| 1 | `src/pipeline/fetch_kaggle_data.sas` | Downloads, unzips and checks each file in `config/datasets.csv` |

## Planned, Not Built

| Step | Program |
| --- | --- |
| 2 | `ingest_source_files.sas`, `load_staging.sas` |
| 3 | `build_kpi_tables.sas`, with a parity check against the Python results |
| 4 | `load_star_schema.sas` |
| 5 | `score_high_cost_members.sas` |
| 6 | `export_results.sas`, the workbook and the published dashboard |

## The Kaggle Download

1. A file already in `data/raw/<client_id>/` is checked, not downloaded again.
2. Otherwise SAS asks Kaggle for the zip without a login. If Kaggle refuses, it uses
   `kaggle.json` from the SAS OnDemand home folder.
3. Kaggle answers with a redirect to a storage server. The program follows it by hand and sends
   the login to Kaggle only.
4. The file must be a zip, hold the named CSV, and have the columns and row count in
   `config/datasets.csv`. Its row count and SHA-256 go to the log.

`dataset_version` in `config/datasets.csv` is blank until the first run, which means the latest
version.

## What Is Never Committed

- Anything under `data/`: the Kaggle files and the SAS datasets built from them.
- Any login. CI fails on a committed `kaggle.json`, or on a token in any file or log.
