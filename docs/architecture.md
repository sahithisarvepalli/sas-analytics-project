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
| 2 | `src/pipeline/ingest_source_files.sas` | Reads each CSV into the common columns through `config/column_map.csv` |
| 3 | `src/pipeline/load_staging.sas` | Builds the shared claim, member and provider tables in `data/processed/staging/` |

## Planned, Not Built

| Step | Program |
| --- | --- |
| 4 | `build_kpi_tables.sas`, with a parity check against the Python results |
| 5 | `load_star_schema.sas` |
| 6 | `score_high_cost_members.sas` |
| 7 | `export_results.sas`, the workbook and the published dashboard |

## The Kaggle Download

1. A file already in `data/raw/<client_id>/` is checked, not downloaded again.
2. Otherwise SAS asks Kaggle for the zip without a login. If Kaggle refuses, it uses
   `kaggle.json` from the SAS OnDemand home folder.
3. Kaggle answers with a redirect to a storage server. The program follows it by hand and sends
   the login to Kaggle only.
4. The file must be a zip, hold the named CSV, and match the columns, row count and
   SHA-256 in `config/datasets.csv`. The row count and SHA-256 go to the log.

`dataset_version` is blank, so Kaggle sends its latest version. The SHA-256 is what pins the data:
a new version fails the run until someone checks it and updates `config/datasets.csv`.

## The Shared Tables

`config/column_map.csv` says which source column feeds each common column. Rows for client `*` list
every common column and its default; a client's own rows name a source column or another default.
`member_id` defaults to the row number, because neither Kaggle file has a member ID.

The rules are written in SAS, in `src/macros/stage_client.sas`. They follow
`insurance-analytics-project`, so CI can compare the totals. No Python touches the data:

- Amounts are rounded to cents row by row, before any total.
- Without a birth date, it is the run date minus the age times 365.25 days. The age is then the days
  since birth divided by 365, rounded down.
- A member or provider with several claims takes the values of the first one.

One unusable row stops the run, and the shared tables keep their last good contents. Member and
provider IDs must be numbers for now.

## What Is Never Committed

- Anything under `data/`: the Kaggle files and the SAS datasets built from them.
- Any login. CI fails on a committed `kaggle.json`, or on a token in any file or log.
