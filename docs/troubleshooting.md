# Troubleshooting

Start with `make sas-check`. It signs in and changes nothing, so it separates a connection problem
from a problem in the SAS code.

## Set Up and Check the Connection

Run these in the VS Code terminal, in the repo folder.

1. Find your home region. Sign in to SAS OnDemand, open SAS Studio and look at the web address. It
   contains one of these codes:

   | Code | Region |
   | --- | --- |
   | `usw2` | US 1 |
   | `usw2-2` | US 2 |
   | `euw1` | Europe 1 |
   | `apse1` | Asia Pacific 1 |
   | `apse1-2` (default) | Asia Pacific 2 |

2. Save your login. This asks for your user ID, password and region, then signs in to test them:

   ```bash
   make sas-login
   ```

3. Test the connection again at any time:

   ```bash
   make sas-check
   ```

   It works when you see the region and the SAS release:

   ```text
   Signing in to SAS OnDemand (region apse1-2)...
   Connected to SAS OnDemand, SAS 9.04.01M9P060525.
   ```

4. Run the branch with `make sas-run` ([setup-sas-ondemand.md](setup-sas-ondemand.md)).

To change only the region, without typing the password again:

```bash
git config sas.region apse1-2
make sas-check
```

`git config sas.region` shows the saved region.
[devcontainer.md](devcontainer.md#the-sas-ondemand-login) says where the login is kept.

## Connection Problems

### The Spawner Timed Out

```text
The application could not log on to the server "odaws02-apse1.oda.sas.com:8591".
The load balancing object spawner timed out.
Stopped: Could not connect to SAS OnDemand (SASIOConnectionTerminated).
```

The server answered but did not start a SAS session. We got this with region `apse1` when the
account's region was `apse1-2`. The two codes are easy to mix up, and so are `usw2` and `usw2-2`.

1. Compare the region in the message with the code in the SAS Studio web address. If they differ,
   change the region as shown above. The login is already saved.
2. If they match, submit `proc options option=work; run;` in SAS Studio to see whether SAS runs
   there. Then sign out, wait a few minutes and run `make sas-check` again.

### Other Connection Messages

| You see | Do this |
| --- | --- |
| No login question in the terminal | Run `make sas-login` |
| `No SAS OnDemand login is saved` | Run `make sas-login` |
| `Could not connect to SAS OnDemand`, without a spawner timeout | Check the region, then run `make sas-login` to type the password again. If it still fails, try another network: some block port 8591 |
| `Java was not found` | In the dev container, choose **Rebuild Container**. Otherwise install Java, or set `JAVA` to its path |
| `SASPy is not installed` | Run `make sas-setup` |
| `Other users can read` the login file | Run the `chmod 600` command it shows |

## Run Problems

| You see | Do this |
| --- | --- |
| `Commit these files first` | Commit the files it lists. It checks only `config/`, `src/`, `tests/` and `ondemand/` |
| `Git does not know who you are` | Run the two `git config` commands it shows, with the name and email you use on GitHub. GitHub's **Settings > Emails** has a `noreply` address if you want to keep yours private |
| `git commit failed: Author identity unknown` | The SAS run passed. Set the name and email as above, then run `git add results`, `git commit -m "test: save SAS OnDemand logs"` and `git push`; no new run is needed |
| `save_logs.sas did not finish` | Read the errors and last lines it shows for each program. The full logs are in `results/logs/`; `not written` means the run stopped before that program |
| `GitHub has newer commits` | Run the `git pull --rebase` command it shows, then run again |
| `Kaggle is busy (HTTP 429)` | Kaggle refused three tries. Wait a few minutes and run again; a login does not help |
| `Download with the login failed too` | Download the dataset from Kaggle, upload the CSV to `data/raw/<client_id>/` in the run folder (`sas-analytics-run`, or `sas-analytics-project` by hand), and run again |
| `rows where config/source_files.csv expects` | Kaggle published a new version: see [When Kaggle changes a file](add-or-update-a-dataset.md#when-kaggle-changes-a-file) |
| `SHA-256 differs from config/source_files.csv` | The file has the same shape but other values: a new Kaggle version, or a damaged copy in `data/raw/`. To rule out the copy, [download the file again](add-or-update-a-dataset.md#download-a-file-again) |
| `missing column(s)` | A column named in `config/column_map.csv` is missing from the CSV: fix the name in the map |
| `not in config/column_map.csv` | The CSV has a column that nobody mapped: map it, or mark it `_IGNORE_` |
| `has a code that config/value_map.csv does not list` | Find the code in the source file and add its label to the map |
| `in 2 row(s) such as` | The message names each broken rule and its first rows. Fix the mapping, or handle the value in `stage_client.sas` |

## CI Problems

| You see | Do this |
| --- | --- |
| `missing` or `stale` | Run `make sas-run` on this branch |
| `shellcheck: not found` or another missing tool in `make lint` | Run `make install`. The dev container was built before that tool was added |
| `not declared with EXPECT-LOG` | Fix the program, or declare the message if it is intended ([quality-checks.md](quality-checks.md)) |

## SAS Studio Problems

These apply only when you run the programs by hand.

| You see | Do this |
| --- | --- |
| `[get_repo] Pull failed` | Delete the `sas-analytics-project` folder and submit again |
| `[get_repo] Clone failed` | On GitHub choose **Code**, **Download ZIP**, and upload the files to `sas-analytics-project` with the same folders |
| The **LOG** tab stays empty | Submit `proc printto; run;` |
