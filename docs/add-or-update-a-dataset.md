# Add or Update a Dataset

The data comes from Kaggle. The files in `config/` only tell SAS what to download and how to read
it. Nothing updates them automatically: you edit them in a pull request.

| File | Tells SAS |
| --- | --- |
| `config/datasets.csv` | Which Kaggle file to download, and how to check it is the right one |
| `config/column_map.csv` | Which column in that file feeds each common column |

## Add a Client

### 1. Describe the file

On a new branch, add one row to `config/datasets.csv`:

| Field | Where to find it |
| --- | --- |
| `client_id` | You choose it. Letters, digits and `_`, starting with a letter, 23 characters at most |
| `client_name` | You choose it. No real client names: the repo is public |
| `kaggle_owner`, `kaggle_dataset` | The page address: `kaggle.com/datasets/<owner>/<dataset>` |
| `dataset_version` | Leave blank |
| `source_file` | The file name on the page's **Data** tab. It must be a CSV |
| `expected_rows`, `sha256` | Leave blank for now. Step 3 gives you both |
| `expected_paid_total` | Leave blank for now. Step 4 says how to work it out |
| `region_detail` | `all` to commit every region's results, or `top10` for only the ten largest. Use `top10` if a region can hold a single claim |

### 2. Map the columns

Read the column descriptions on the Kaggle page and look at a few rows. For each common column, ask
which source column means the same thing:

| Common column | Default without a match |
| --- | --- |
| `paid_amount` | None: you must map it |
| `age`, `dob` | Blank. Map `dob` if the file has it, otherwise `age` |
| `claim_id` | The row number, so a claim that is in the file twice counts twice |
| `member_id` | The row number, so each row counts as a new member |
| `provider_id` | `1` |
| `service_date` | `2023-01-01` |
| `diagnosis_code`, `procedure_code` | `Z00`, `99213` |
| `billed_amount`, `allowed_amount` | `0` |
| `place_of_service` | `Office` |
| `gender` | `U` |
| `region`, `specialty`, `provider_region` | `Unknown` |
| `smoker` | Blank, which becomes `Unknown`. Otherwise yes or no |
| `in_network` | `True` |

- **Match:** add a row to `config/column_map.csv`, such as `client_b,Billing Amount,paid_amount,`.
- **No match:** add nothing. SAS uses the default, which is a placeholder and not real data.
- **Not used:** add a row with `_IGNORE_`, such as `client_a,bmi,_IGNORE_,`. A column without any row
  stops the run, because a new column may mean that the file changed or holds personal data.
- **Another default for this client:** leave the source column empty, as in
  `client_b,,place_of_service,Hospital`.

Some matches are a choice. `client_b` has no region column, so its `Hospital` column feeds `region`.

IDs and amounts must be plain numbers, and dates must be `YYYY-MM-DD`. A claim ID must not repeat, a
service date must not be after the run date, and an age must be 0 to 120.

A file that breaks these rules stops the run. SAS first lists every missing and every new column. Once
the columns are right, it lists every rule that a value breaks, with the first three data rows of
each. The log never shows the value itself, because the log is public.

### 3. Get the row count and SHA-256

Commit the two files, then run `make sas-run`. **This first run stops with an error on purpose**,
because `expected_rows` is blank. Nothing is pushed. Open
`results/logs/src/pipeline/run_pipeline.log` and find the new client's line:

```text
NOTE: [fetch_kaggle_data] PASS <client_id>: <file> rows=<n> sha256=<64 characters>
```

Check that the row count matches the Kaggle page, then copy both values into `config/datasets.csv`.
If the line is missing, the first `ERROR` in the log says why.

Also read the client's `[load_staging] PASS` line after step 5. It counts what SAS allows but you
should know about: repeated rows, negative amounts, and members or providers with different details
in different claims.

### 4. Add the expected paid total

SAS cannot tell that you mapped the wrong column, so it compares its paid total with one you work
out separately. Download the CSV outside this repo, round each paid amount to cents and add them up,
for example in a spreadsheet. Put it in `expected_paid_total` in
`config/datasets.csv` with two decimals and no commas, such as `17755825.19`.

Do not copy the total from the SAS log: that would only compare SAS with itself.

### 5. Run it again

Commit and run `make sas-run`. It pushes the logs once every check passes. Then open the pull
request.

## When Kaggle Changes a File

A new download that differs from `config/datasets.csv` stops the run with
`rows where config/datasets.csv expects` or `SHA-256 differs from config/datasets.csv`. SAS deletes
that download.

1. Look at the Kaggle page to see what changed, and whether you want the new version.
2. Clear `expected_rows` and `sha256` for that client. If columns were renamed, fix
   `config/column_map.csv`.
3. Follow steps 3 to 5 above, and update `expected_paid_total`.

### Download a File Again

A copy already in SAS OnDemand is not downloaded again, so the runs keep using it. To replace it,
delete the CSV in **Files (Home)** in SAS Studio, then run `make sas-run`. The file is in
`sas-analytics-run/data/raw/<client_id>/`.

When you run by hand, the folder is `sas-analytics-project` instead, and
[`FORCE_DOWNLOAD`](setup-sas-ondemand.md#settings-for-one-session) does the same without a delete.

## When You Change a Mapping or Default

Edit `config/column_map.csv`, commit and run `make sas-run`.
