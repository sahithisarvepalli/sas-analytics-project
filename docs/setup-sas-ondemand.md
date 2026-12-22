# SAS OnDemand Setup and Runs

Edit and push from your clone. SAS OnDemand only pulls, runs and hands back a zip.

## One-Time Setup

1. Sign in to SAS OnDemand for Academics and open SAS Studio.
2. On GitHub, open `ondemand/get_repo.sas`, choose **Raw** and copy all of it.
3. In SAS Studio, paste it into a new program and save it in **Files (Home)** as
   `get_repo.sas`.

## Every Run

1. Submit `get_repo.sas`. It ends with `NOTE: [get_repo] DONE`.
2. Open and submit `sas-analytics-project/ondemand/check_setup.sas`. It ends with
   `NOTE: [check_setup] DONE`.
3. Submit `ondemand/save_logs.sas`. It runs the SAS tests and the pipeline, and says how many
   `ERROR` and `WARNING` lines each log has. `test_fetch_macros` has 1 `ERROR` on purpose;
   `run_pipeline` should have none.
4. Submit `ondemand/zip_results.sas`, then download `sas-analytics-results.zip` from
   **Files (Home)**.
5. In your clone, on the branch you ran:

   ```bash
   unzip -o ~/Downloads/sas-analytics-results.zip
   python ci/check_sas_logs.py --fix
   git add results/logs
   git commit -m "results: save SAS OnDemand logs"
   git push
   ```

`--fix` replaces your SAS OnDemand user ID in the logs. Do not edit a log in any other way.

## Test a Pull Request Branch

Delete the `sas-analytics-project` folder in SAS Studio, set
`%let BRANCH = <branch name>;` in `get_repo.sas`, and submit. This needs SAS 9.4M7 or later; the
first log line shows the release. After the merge, delete the folder and set `BRANCH` back to
`main`. Deleting the folder also deletes `data/`, so the next run downloads the files again.

## If Kaggle Asks for a Login

The program tries without a login first. If the log says `Kaggle needs a login`:

1. In your Kaggle account settings, create an API key.
2. Upload `kaggle.json` to **Files (Home)**, beside the repo folder and not inside it. If Kaggle
   shows a token instead of a file, make the file yourself:

   ```json
   {"username": "<your Kaggle user name>", "key": "<the token>"}
   ```

3. Submit `save_logs.sas` again.

## Settings for One Session

Submit these before `save_logs.sas`:

| Setting | Effect |
| --- | --- |
| `%let FORCE_DOWNLOAD = 1;` | Download again even if the file is there |
| `%let RUN_DATE = 2026-12-08;` | Use this run date instead of today |
| `%let PIPELINE_DEBUG = 1;` | Show macro tracing, except around the Kaggle step |

## Troubleshooting

| You see | Do this |
| --- | --- |
| `[get_repo] Pull failed` | Delete the `sas-analytics-project` folder and submit again |
| `[get_repo] Clone failed` | On GitHub choose **Code**, **Download ZIP**, and upload the files to `sas-analytics-project` with the same folders |
| `Download with the login failed too` | Download the dataset from Kaggle, upload the CSV to `data/raw/<client_id>/`, and run again |
| `rows where config/datasets.csv expects` | Kaggle published a new version: check it, then update `config/datasets.csv` |
| CI: `missing` or `stale` | Run `save_logs.sas` from this branch again and commit both logs |
| CI: `not declared with EXPECT-LOG` | Fix the program, or declare the message if it is intended ([quality-checks.md](quality-checks.md)) |
| The **LOG** tab stays empty | Submit `proc printto; run;` |
