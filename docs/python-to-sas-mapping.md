# Python to SAS Mapping

Which SAS program does the job of each part of
[`insurance-analytics-project`](https://github.com/sahithisarvepalli/insurance-analytics-project).
A row says **Built** only when the program is in this repo.

| Job | Python project | SAS | State |
| --- | --- | --- | --- |
| Settings | YAML config per client | `config/datasets.csv`, `config/column_map.csv`, `pipeline_config.sas` | Built |
| Get the Kaggle files | Download step in the workflow | `fetch_kaggle_data.sas` with `PROC HTTP` and `FILENAME ZIP` | Built |
| Map columns, load staging | pandas and PostgreSQL | `ingest_source_files.sas`, `load_staging.sas` | Built |
| KPI tables | pandas | `build_kpi_tables.sas` with `PROC SQL` | Planned |
| High-cost model | scikit-learn logistic regression | `score_high_cost_members.sas` with `PROC LOGISTIC` | Planned |
| Star schema | DuckDB | `load_star_schema.sas` | Planned |
| Dashboard | Plotly | CI draws the committed SAS results | Planned |

The model makes its own train and test split in SAS and reads no split from Python, so its
scores will be close to the Python ones, not equal. The KPI tables have to match.
