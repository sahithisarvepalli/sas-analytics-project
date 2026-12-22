# Running in SAS OnDemand

One command, `make sas-run`, runs the branch in SAS OnDemand and pushes the logs and results.
[sas-execution-options.md](sas-execution-options.md) explains why it works this way.

## One-Time Setup

Use the dev container: [first-run.md](first-run.md) has every step.

Without it, install Python 3.11 or later, Java 8u162 or later, and Node 24 for `make lint`. Then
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
   `ERROR` and `WARNING` lines each log has. There should be none, except one `ERROR` that
   `test_fetch_macros` causes on purpose.
4. Submit `ondemand/zip_results.sas`, then download `sas-analytics-results.zip` from
   **Files (Home)**.
5. In your clone, on the branch you ran:

   ```bash
   unzip -o ~/Downloads/sas-analytics-results.zip
   python ci/check_sas_logs.py --fix
   git add results
   git commit -m "test: save SAS OnDemand logs"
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

These work only when you run by hand in SAS Studio, not with `make sas-run`. Submit them before
`save_logs.sas`:

| Setting | Effect |
| --- | --- |
| `%let FORCE_DOWNLOAD = 1;` | Download again even if the file is there |
| `%let RUN_DATE = 2026-12-08;` | Use this run date instead of today |
| `%let PIPELINE_DEBUG = 1;` | Show macro tracing, except around the Kaggle step |

## If Something Fails

See [troubleshooting.md](troubleshooting.md).
