# Architecture

SAS does all the data work in SAS OnDemand for Academics. GitHub holds the code, the logs and
the results; GitHub Actions has no SAS, so it only checks and draws them.

```text
Kaggle ──► SAS OnDemand: run_pipeline.sas ──► your clone ──► GitHub Actions
           data/ stays here                   results/       checks, draws the site
```

`make sas-run` drives this from your computer: it sends the code to SAS OnDemand, brings back the
logs and results, checks them and pushes them. The SAS login stays on your computer.

## Built Now

| Step | Program | What it does |
| --- | --- | --- |
| Settings | `src/pipeline/pipeline_config.sas` | Paths, libraries, run date, options; includes the macros |
| Run | `src/pipeline/run_pipeline.sas` | Runs the steps in order; skips the rest after a failed check or any SAS error |
| 1 | `src/pipeline/fetch_kaggle_data.sas` | Downloads, unzips and checks each file in `config/source_files.csv` |
| 2 | `src/pipeline/ingest_source_files.sas` | Reads each CSV into the common columns through `config/column_map.csv`, joins a members file, and turns codes into labels |
| 3 | `src/pipeline/load_staging.sas` | Builds the shared claim, member and provider tables in `data/processed/staging/` |
| 4 | `src/pipeline/load_star_schema.sas` | Builds and checks the star schema in `data/processed/dw/` |
| 5 | `src/pipeline/build_kpi_tables.sas` | Sums the star schema into the KPI and chart tables in `data/processed/kpi/` |
| 6 | `src/pipeline/score_high_cost_members.sas` | Fits and tests the high-cost model for each client |
| 7 | `src/pipeline/export_results.sas` | Writes the tables that are committed to `results/data/<client_id>/` |
| Site | `ci/render/build_site.py` | Draws `results/data/` as web pages and Excel workbooks |

## The Kaggle Download

1. A file already in `data/raw/<client_id>/` is checked, not downloaded again.
2. Otherwise SAS asks Kaggle for the zip without a login. If Kaggle refuses, it uses
   `kaggle.json` from the SAS OnDemand home folder. While Kaggle is busy (HTTP 429 or 5xx), each
   request is tried up to three times, with and without the login.
3. Kaggle answers with a redirect to a storage server. The program follows it by hand and sends
   the login to Kaggle only.
4. The file must be a zip, hold the named CSVs, and match the row count and SHA-256 in
   `config/source_files.csv`. The row count and SHA-256 go to the log.

`dataset_version` is blank, so Kaggle sends its latest version. The SHA-256 is what pins the data:
a new version fails the run until someone checks it and updates `config/source_files.csv`.

## The Shared Tables

`config/column_map.csv` says which source column feeds each common column. Rows for client `*` list
every common column and its default; a client's own rows name a source column or another default.
`member_id` defaults to the row number, because the files of `client_a` and `client_b` have no member ID.

`client_c` has three files: inpatient claims, outpatient claims and members. The claims are put under each
other, and a hash object adds the details of each member. A claim without a member stops the run.

The rules are in `src/macros/stage_client.sas`:

- Amounts are rounded to cents row by row, before any total.
- Ages are worked out on the run date, or on `data_as_of` in `config/datasets.csv`.
- Without a birth date, it is that date minus the age times 365.25 days, and the age stays as given.
  With a birth date, the age is the whole years since the last birthday (`YRDIF` with `'AGE'`).
- A member or provider with several claims takes the values of the first one. The log counts those
  whose later claims say something else.
- A repeated claim ID stops the run. `client_a` and `client_b` have no claim IDs, so there SAS cannot tell a
  claim sent twice from two claims that look the same. It keeps both, and the log counts them.

One unusable row or a SAS error stops the run, and the shared tables keep their last good contents. Claim,
member and provider IDs must be 1 to 15 digits. Letters in front, as in `CLM123`, are dropped when every ID in
the column has the same ones. The function `parse_id` in `src/macros/define_functions.sas` holds this rule.

## The KPI Tables

`src/macros/summarize_claims.sas` joins the fact table to its member and provider dimensions and sums
it. The high-cost model reads the staged tables, because it needs the exact age.
[output-contract.md](output-contract.md) lists every table and column.

- Age bands are 0-18, 19-30, 31-45, 46-60 and 61+. A newborn, age 0, is in 0-18.
- Paid-to-billed is the paid total divided by the billed total. It is blank without billed amounts,
  which no Kaggle file here has. It is not a loss ratio, which compares claims with premiums, and no
  source has premiums.
- The run stops if a KPI table's claims or paid total differ from the fact table, so a claim
  lost or doubled in a join cannot go unnoticed.

### Conditions

A member can have several chronic conditions, so they are not a column of `dim_member`. `stage_conditions.sas`
makes one row per member and condition in `staging.member_condition`, and `summarize_conditions.sas` works
out what the members with each condition cost. These rows overlap, so they are not part of the totals check.

## The High-Cost Model

`PROC LOGISTIC` predicts which members are in the top 10% by paid total, from age, region,
network, smoking and chronic conditions.

- A fifth of the members, taken from both classes with a fixed seed, is held back. The scores come
  only from them, and a second run gives the same scores.
- Both classes weigh the same in training, because only 10% of members are high-cost.
- A region needs 100 training members. Smaller ones are grouped as `Other`, or join the largest
  region when that group is too small as well.
- A column with one value is left out. The log lists the columns used.
- A client with fewer than 55 high-cost members, or fewer than 11 among its test members, gets no model and
  blank scores.

Read the scores together. Calling nobody high-cost is already 90% accurate, so look at sensitivity,
the share of high-cost members found, and AUC, where 0.5 is guessing and 1 is perfect. Predictions
for single members are never saved.

| Client | AUC | Sensitivity | What it means |
| --- | --- | --- | --- |
| `client_a` | 0.95 | 93% | Useful. Without smoking the AUC was 0.52 |
| `client_b` | 0.50 | 50% | No better than guessing: only age is left to predict from |
| `client_c` | 0.78 | 71% | Useful: the chronic conditions say much more than age and state |

The conditions and claims of `client_c` are from the same year. The model therefore explains high cost and
does not forecast it.

The files of `client_a` and `client_b` have no member ID, so each row counts as one member with one claim.
For them the model finds costly rows, not people whose costs add up over several claims.

## The Star Schema

`data/processed/dw/` stays in SAS OnDemand. `client_id` is part of every key except `date_key`,
because two clients can use the same ID. [Star schema](star-schema.md) explains the idea, with an example
query.

| Table | One row per | Holds |
| --- | --- | --- |
| `fact_claims` | Claim | Member, provider and date keys, amounts, codes |
| `dim_member` | Member | Birth date, gender, region, age band |
| `dim_provider` | Provider | Specialty, network, region |
| `dim_date` | Day, from 2010 or the first claim to a year after the run date | Year, quarter, month, weekday |
| `dw_checks` | Check | Number of failures, always 0 after a good run |

The new tables replace the old ones only when no claim is missing or changed, no key repeats, and
every claim has its member, provider and date. A failed run keeps the last good tables. A SAS
error counts as a failed check, even when the query that should have found it returned nothing.

## The Site

`make site` writes `site/`, which is never committed. Open `site/index.html` in a browser. Each client
has one page with up to nine reports, and an Excel workbook with one sheet per result file.

- A column that holds only a default value, such as `Z00` or in network, is never in the result
  files: `export_results.sas` leaves it out, and CI fails a file that has one. The page says which
  reports are missing. `config/column_map.csv` shows which columns a client's file really has.
- Amounts carry the source file's own name, such as `Billing Amount`. SAS calls them `paid_amount`.
- Every number is read from `results/data/`. Python formats and draws it, and calculates nothing.
- `.github/workflows/publish-site.yml` publishes to GitHub Pages when results, config or the page
  change on `main`, and only after `make validate` passes. In the repo settings, **Pages > Source**
  must be **GitHub Actions**.
- Each pull request has a `site-preview` file to download from its `Validate` run.

## What Is Never Committed

- Anything under `data/`: the Kaggle files and the SAS datasets built from them.
- Region tables of a client whose `region_detail` is not `all` in `config/datasets.csv`. The regions
  of `client_b` are hospitals, and a hospital with one claim would show that claim's amount.
- A group of fewer than 11 members, even if it has more claims. `hide_small_groups.sas` leaves it out, with the next smallest group
  when the total would give the hidden one away. CI checks that no group has fewer than 11 claims.
- Any login. CI fails on a committed `kaggle.json`, or on a token in any file or log.
