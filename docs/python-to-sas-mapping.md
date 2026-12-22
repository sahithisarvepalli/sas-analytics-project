# Python to SAS Mapping

Which SAS program does each job that Python tools often do. A row says **Built** only when the
program is in this repo.

| Job | Python tool | SAS | State |
| --- | --- | --- | --- |
| Settings | YAML config per client | `config/datasets.csv`, `config/column_map.csv`, `pipeline_config.sas` | Built |
| Get the Kaggle files | Download step in the workflow | `fetch_kaggle_data.sas` with `PROC HTTP` and `FILENAME ZIP` | Built |
| Map columns, load staging | pandas and PostgreSQL | `ingest_source_files.sas`, `load_staging.sas` | Built |
| KPI tables | pandas | `build_kpi_tables.sas` with `PROC SQL` | Built |
| Write the result files | pandas | `export_results.sas` with a `DATA` step | Built |
| High-cost model | scikit-learn logistic regression | `score_high_cost_members.sas` with `PROC LOGISTIC` | Planned |
| Star schema | DuckDB | `load_star_schema.sas` with `PROC SQL` checks | Built |
| Dashboard | Plotly | CI draws the committed SAS results | Planned |

The model makes its own train and test split in SAS and reads no split from Python.
