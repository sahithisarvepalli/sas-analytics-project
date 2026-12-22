# Running in SAS OnDemand

One command, `make sas-run`, runs the branch in SAS OnDemand and pushes the logs and results.
[sas-execution-options.md](sas-execution-options.md) explains why it works this way.

## One-Time Setup

Use the dev container: [devcontainer.md](devcontainer.md) covers setup and the SAS login.

Without it, install Python 3.11 or later, Java 8u162 or later, and Node 22 for `make lint`. Then
run `make install`, `make sas-setup` and `make sas-login` in the clone. On Windows the login file is
`_authinfo` instead of `.authinfo`.

The connection uses port 8591, which some office networks block.

## Every Run

Commit your changes on the pull request branch, then:

```bash
make sas-run
```

Without `make`, run `python ondemand/run_on_sas.py`. It:

1. copies the committed SAS code to `~/sas-analytics-run` in SAS OnDemand;
2. runs the SAS tests and the pipeline there;
3. downloads the logs and results, removes your SAS user ID and runs the CI log checks;
4. commits `results/` and pushes your branch.

If a check fails, it prints the problem and commits nothing. The logs stay in `results/logs/` for
you to read. To stop before the commit even when all is well, run
`python ondemand/run_on_sas.py --no-push`.

Run `make sas-run` when the SAS code or `config/` changed. Docs and CI changes need no new run.

## By Hand, If the Command Fails

### Set Up SAS Studio

1. Sign in to SAS OnDemand for Academics and open SAS Studio.
2. On GitHub, open `ondemand/get_repo.sas`, choose **Raw** and copy all of it.
3. In SAS Studio, paste it into a new program and save it in **Files (Home)** as
   `get_repo.sas`.

### Run and Save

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

### Test a Pull Request Branch

Delete the `sas-analytics-project` folder in SAS Studio, set
`%let BRANCH = <branch name>;` in `get_repo.sas`, and submit. This needs SAS 9.4M7 or later; the
first log line shows the release. After the merge, delete the folder and set `BRANCH` back to
`main`. Deleting the folder also deletes `data/`, so the next run downloads the files again.

## If Kaggle Asks for a Login

The program tries without a login first. If the log says `Kaggle needs a login`:

1. In your Kaggle account settings, create an API key.
2. Upload `kaggle.json` to **Files (Home)**, in the home folder itself. If Kaggle
   shows a token instead of a file, make the file yourself:

   ```json
   {"username": "<your Kaggle user name>", "key": "<the token>"}
   ```

3. Run `make sas-run` again.

## Settings for One Session

These work in SAS Studio. Submit them before `save_logs.sas`:

| Setting | Effect |
| --- | --- |
| `%let FORCE_DOWNLOAD = 1;` | Download again even if the file is there |
| `%let RUN_DATE = 2026-12-08;` | Use this run date instead of today |
| `%let PIPELINE_DEBUG = 1;` | Show macro tracing, except around the Kaggle step |

## Troubleshooting

| You see | Do this |
| --- | --- |
| `Could not connect to SAS OnDemand` | Run `make sas-login` again, or try another network |
| `GitHub has newer commits` | Run the `git pull` command it shows, then run again |
| `Download with the login failed too` | Download the dataset from Kaggle, upload the CSV to `data/raw/<client_id>/` in the run folder (`sas-analytics-run`, or `sas-analytics-project` by hand), and run again |
| `rows where config/datasets.csv expects` | Kaggle published a new version: check it, then update `config/datasets.csv` |
| CI: `missing` or `stale` | Run `make sas-run` on this branch |
| CI: `not declared with EXPECT-LOG` | Fix the program, or declare the message if it is intended ([quality-checks.md](quality-checks.md)) |
| `[get_repo] Pull failed` | Delete the `sas-analytics-project` folder and submit again |
| `[get_repo] Clone failed` | On GitHub choose **Code**, **Download ZIP**, and upload the files to `sas-analytics-project` with the same folders |
| The **LOG** tab stays empty | Submit `proc printto; run;` |
