# Beginner Guide

What this project does and why, for someone who has never seen SAS.

## Words to Know First

| Word | Meaning |
| --- | --- |
| Claim | One request to an insurer to pay for care, such as a doctor's visit |
| Member, provider | The insured person, and the doctor or hospital that gave the care |
| In network | The doctor or hospital has a price agreement with the insurer |
| Pipeline | Steps that turn raw files into results, the same way every time |
| Key | The column that identifies a row, such as a claim number |
| Join | Looking up a row of one table in another, such as a claim's member to find the region |
| KPI | A number people watch, such as the average amount per claim |
| Star schema | Tables arranged for reports: a fact table of claims in the middle, with who, where and when around it |
| AUC | How well a model ranks people. 0.5 is a coin toss and 1 is perfect |
| Branch, pull request, merge | A separate copy of the code to work on, a request to add it to `main`, and adding it |
| CI | GitHub checks every change by itself |
| Dev container | A ready-made setup that opens in VS Code, with every tool installed |

Joins are where totals go wrong most often. If a member is listed twice, their claims count twice. If a
member is missing, their claims vanish. Neither gives an error, so this project checks the totals.

On this page:

1. [What Comes Out](#1-what-comes-out)
2. [SAS in Ten Minutes](#2-sas-in-ten-minutes)
3. [The Main Idea: a Log as Proof](#3-the-main-idea-a-log-as-proof)
4. [Follow One Claim Through the Pipeline](#4-follow-one-claim-through-the-pipeline)
5. [What Happens When You Run It](#5-what-happens-when-you-run-it)
6. [What GitHub Checks](#6-what-github-checks)
7. [Best Practices to Take Away](#7-best-practices-to-take-away)
8. [Run It Yourself](#8-run-it-yourself)
9. [Where to Find Things](#9-where-to-find-things)
10. [What It Does Not Do](#10-what-it-does-not-do)
11. [Check Yourself](#11-check-yourself)

## 1. What Comes Out

- A [website](https://sahithisarvepalli.github.io/sas-analytics-project/) with a page and an Excel workbook
  for each of three made-up clients: Acme Health Plans, MedTrust Group and Medicare Synthetic 2009.
- The small result tables behind it, in [`results/data/`](../results/data/).
- The SAS logs that show how each number was made, in [`results/logs/`](../results/logs/).

SAS works out every number. Python only draws them.

## 2. SAS in Ten Minutes

SAS is a paid program for working with data. Banks, insurers and drug companies have used it for decades.
This project uses **SAS OnDemand for Academics**, a free service for learning. You use it through a website
called SAS Studio, and the work happens on SAS's computers.

SAS code has three main parts.

**A DATA step** goes through a table row by row:

```sas
data work.claims;
  set work.raw;
  paid_amount = round(paid_amount, 0.01);
run;
```

Read it as: make a table `claims` from the table `raw`, and round each amount to cents.

**A PROC** is a ready-made procedure. `PROC SQL` asks questions of tables:

```sas
proc sql;
  select region, count(*) as claims, sum(paid_amount) as paid_total
    from work.claims
    group by region;
quit;
```

**A macro** is a piece of SAS code with a name, so it can be used again. Its name starts with `%`, and `&`
marks a value to fill in:

```sas
%stage_client(source=work.source, claims=work.claim, as_of=&RUN_DATE.)
```

Three more words:

| Word | Meaning |
| --- | --- |
| Dataset | A SAS table |
| Library | A folder of datasets with a short name. `dw.fact_claims` is the dataset `fact_claims` in the library `dw` |
| `WORK` | The library for temporary tables. It is emptied when the session ends |

### The Log

Every SAS run writes a **log**. It repeats the code and says what happened:

| Line starts with | Meaning |
| --- | --- |
| `NOTE:` | Information, such as how many rows were read |
| `WARNING:` | Something looks odd, and SAS went on |
| `ERROR:` | A step failed |

The surprise for newcomers is that some notes are serious. `NOTE: Missing values were generated` can mean
that a total is wrong, and SAS does not call it an error. SAS programmers therefore read the log before
the results.

## 3. The Main Idea: a Log as Proof

On most projects, GitHub runs the code to check it. It cannot do that here, because SAS needs a licence and
GitHub's computers have none. So how can a reviewer know that the SAS code works?

**The answer: a person runs it, and the log is saved with the code.** GitHub then checks the log.

But a log could be old, or belong to other code. So each log starts with a fingerprint (SHA-256) of every
source file that was used:

```text
NOTE: [save_log] SOURCE src/pipeline/run_pipeline.sas sha256=<64 characters>
```

GitHub works out the fingerprints of the files in the repo and compares. If someone changes one letter of a
program without running it again, they no longer match and the check fails.

It works like the seal on a parcel. It shows that the contents changed after it was closed. It catches
mistakes, not someone who forges a log on purpose.

## 4. Follow One Claim Through the Pipeline

This row is made up, in the layout of Acme's file. We follow it with a run date of 22 December 2026.

```text
age,sex,bmi,children,smoker,region,charges
41,female,27.5,1,no,northwest,7421.456
```

[`run_pipeline.sas`](../src/pipeline/run_pipeline.sas) runs seven programs in order. If one fails, the rest
are skipped.

### Step 1: Download

[`fetch_kaggle_data.sas`](../src/pipeline/fetch_kaggle_data.sas) downloads the files from Kaggle, a website
for sharing datasets. It then checks the number of rows and the fingerprint against
[`config/source_files.csv`](../config/source_files.csv). The expected totals are in
[`config/datasets.csv`](../config/datasets.csv):

| Client | File | Rows | Expected total |
| --- | --- | ---: | ---: |
| `client_a` (Acme) | `insurance.csv` | 1,338 | 17,755,825.19 |
| `client_b` (MedTrust) | `healthcare_dataset.csv` | 55,500 | 1,417,432,041.95 |
| `client_c` (Medicare) | Two claims files | 558,211 | 556,543,140.00 |
| | One members file | 138,556 | |

If Kaggle publishes a changed file, the run stops until a person has looked at it. The files stay in SAS
OnDemand and are never saved in the repo.

### Step 2: Read the Columns

Acme says `charges`, MedTrust says `Billing Amount`, and both mean the amount.
[`config/column_map.csv`](../config/column_map.csv) says so:

```text
client_a,claims,charges,paid_amount,
client_b,claims,Billing Amount,paid_amount,
client_a,claims,bmi,_IGNORE_,
```

Every column in the file must be in this map. Ones we do not need are marked `_IGNORE_`. A new column stops
the run, because it may mean that the file changed or holds personal data.

The Medicare members are in a file of their own, so SAS looks up the member of each claim there. That file
says `1` for male, and [`config/value_map.csv`](../config/value_map.csv) holds what each code means.

Everything is still text at this point.

### Step 3: Clean

[`stage_client.sas`](../src/macros/stage_client.sas) turns text into numbers and dates. Our row becomes:

| Column | Value | Where it came from |
| --- | --- | --- |
| `claim_id`, `member_id` | The row number | The file has no IDs |
| `paid_amount` | 7421.46 | Rounded to cents |
| `dob` | 1985-12-21 | Run date minus 41 × 365.25 days |
| `smoker` | Yes or No | From `no` in the file, so `No` |
| `region` | northwest | From the file |
| `service_date` | 2023-01-01 | A placeholder: the file has no dates |
| `diagnosis_code` | Z00 | A placeholder: the file has none |

A **placeholder** fills a column that the file lacks, so every client's table has the same shape. It is not
data. Step 7 and the website take care that nobody reads it as data.

Each row is then tested against 17 rules, such as "age is 0 to 120" and "the paid amount is a
number". One unusable row stops the run. The message gives the rule and the row number but not the value,
because the log is public.

Finally the total must equal the expected total in the table above. That number was worked out outside SAS,
so it would reveal a wrong column in the map.

### Step 4: Star Schema

[`load_star_schema.sas`](../src/pipeline/load_star_schema.sas) arranges the tables for reporting:
`fact_claims` in the middle, with `dim_member`, `dim_provider` and `dim_date` around it. Our member is 41,
so `dim_member` gives them the age band `31-45`.

Seven checks run before the new tables replace the old ones: no claim is missing or changed, no key repeats,
and each claim has its member, provider and date. If one fails, the last good tables stay.

### Step 5: Add Up

[`summarize_claims.sas`](../src/macros/summarize_claims.sas) joins the tables and builds twelve summaries. Our
claim becomes part of this row in
[`kpis.csv`](../results/data/client_a/kpis.csv), if you imagine it in the file:

```text
age_band,member_region,in_network,claims,paid_total,paid_avg
31-45,northwest,True,96,1117738.19,11643.106146
```

The seven main tables must each add up to the fact table. A claim lost or doubled in a join stops the run.

### Step 6: Predict

[`score_high_cost_members.sas`](../src/pipeline/score_high_cost_members.sas) uses `PROC LOGISTIC` to predict
who is in the top 10% by total amount. A fifth of the members is held back for the test.

| Client | AUC | High-cost members found | In plain words |
| --- | ---: | ---: | --- |
| Acme | 0.95 | 93% | Useful, mostly thanks to the smoking column |
| MedTrust | 0.50 | 50% | A coin toss. Only age is left to learn from |
| Medicare | 0.78 | 71% | Useful, mostly thanks to the chronic conditions |

Only these scores are saved. The prediction for a single person never is.

### Step 7: Export

[`export_results.sas`](../src/pipeline/export_results.sas) writes the result files. It leaves out groups of
fewer than 11 members, and one more when subtraction would reveal them.

MedTrust gets an extra rule. Its file has no region, so its hospitals are used as regions, and many
hospitals have only a few claims. For MedTrust, only the ten largest are saved.

The website then drops every column and report that holds only placeholders. That is why Acme has no monthly
chart.

## 5. What Happens When You Run It

One command does the work: `make sas-run`.

```text
 your computer                       SAS OnDemand                  GitHub
 ─────────────                       ────────────                  ──────
 1. code is committed? ──copy──────► 2. run 5 tests
                                        run the pipeline
 4. check the logs     ◄──download── 3. write logs and results
 5. commit and push    ──────────────────────────────────────────► 6. check again
                                                                   7. after the merge,
                                                                      draw the website
```

It uses **SASPy**, a Python package made by SAS, to sign in to SAS OnDemand. The password is in a file in
your home folder, never in the repo. If a check fails at step 4, nothing is pushed.

[sas-execution-options.md](sas-execution-options.md) lists the other ways we looked at, and why we chose
this one.

## 6. What GitHub Checks

Every pull request must pass one check, `validate`. In plain words, it asks:

| Question | Fails when |
| --- | --- |
| Did the SAS code run? | A log is missing, cut off or made from other code |
| Did it run cleanly? | The log has an error, a warning or a risky note that the program did not announce |
| Did every test case pass? | A test has fewer `PASS` lines than cases |
| Are these the results of that run? | A result file differs from the rows and fingerprint in the log |
| Is anyone exposed? | A result has a group under 11 claims, or source data was saved in the repo |
| Is a password in the repo? | A file or log holds a login or token |

Sometimes a test causes an error on purpose, to prove that the pipeline stops. The program then announces
it:

```text
EXPECT-LOG: 1 NOTE Missing values were generated
```

[quality-checks.md](quality-checks.md) has the full list.

## 7. Best Practices to Take Away

You can use these in any SAS project.

- **Read the log before the results.** A serious problem can be only a `NOTE`.
- **Save the log with the code.** Others can then see that the program ran, and with which code.
- **Stop at the first error.** Later steps would otherwise work with wrong data.
- **Check new tables before replacing old ones.** If a check fails, the last good tables stay.
- **Compare totals with a number from outside the program.** The program cannot find its own mistake.
- **Test the failures too.** A check that has never complained may not work.
- **Say what you do not know.** Leave placeholders out of reports, and count odd rows in the log.
- **Keep settings out of the code.** Column names and expected totals are in `config/`.

## 8. Run It Yourself

**Look at the results without SAS.** You need Python 3.11 or later:

```bash
make site
```

Then open `site/index.html` in a browser. This draws the saved results. Nothing is calculated again.

**Run the SAS code.** You need a free SAS OnDemand account, Docker, VS Code and your own copy (fork) of the
repo. [first-run.md](first-run.md) has every step. In short:

1. Open the repo in VS Code and choose **Reopen in Container**.
2. Enter your SAS login when the terminal asks.
3. Create a branch, then run `make sas-run`.

**Read a log.** Open [`run_pipeline.log`](../results/logs/src/pipeline/run_pipeline.log) and search for
`PASS`. In a few lines you see the whole run:

```text
NOTE: [fetch_kaggle_data] PASS client_a: insurance.csv rows=1338 sha256=...
NOTE: [load_staging] PASS client_a: claims=1338 members=1338 providers=1 paid_total=17755825.19 ...
NOTE: [load_star_schema] PASS all clients: claims=615049 members=195394 providers=5412 dates=7302
NOTE: [run_pipeline] DONE. All steps passed for RUN_DATE=2026-12-28.
```

1,338 + 55,500 + 558,211 = 615,049, so no claim was lost on the way to the star schema.

## 9. Where to Find Things

| You want to | Open |
| --- | --- |
| Follow the run order | [`run_pipeline.sas`](../src/pipeline/run_pipeline.sas) |
| See or change a client's columns | [`config/`](../config/), and [how to add a client](add-or-update-a-dataset.md) |
| Read the business rules | [`stage_client.sas`](../src/macros/stage_client.sas) |
| Read how KPIs are worked out | [`summarize_claims.sas`](../src/macros/summarize_claims.sas) |
| Learn the star schema with a query | [star-schema.md](star-schema.md) |
| Fix a failed run | [troubleshooting.md](troubleshooting.md) |
| Learn SAS tricks from the code | Search the repo for `REMEMBER:` |

## 10. What It Does Not Do

- **It does not run every night.** It runs when a person starts it.
- **It cannot follow a person over time.** Two of the three datasets have
  no member ID, so each row counts as a new member. The Medicare claims have one, but cover one year.
- **It keeps no history.** Each run rebuilds the tables.
- **It has no premiums**, so it cannot show a true loss ratio. It has paid-to-billed instead, which is
  blank for every client, because no file has billed amounts.
- **It is not for commercial use.** SAS OnDemand is for learning.

## 11. Check Yourself

1. You fix a spelling mistake in a comment in `stage_client.sas` and push. The check turns red. Why?
2. You fix a spelling mistake in this guide. Do you need to run SAS again?
3. Why is the expected total worked out outside SAS?
4. Acme's cleaned table says that every claim was on 1 January 2023. Is that true?
5. A log has no `ERROR` line. Is the run fine?

Answers:

1. The file's fingerprint changed, so the saved log no longer belongs to it. Run `make sas-run`.
2. No. Only `src/`, `config/`, `tests/` and `save_logs.sas` count.
3. Otherwise SAS would be compared with itself, and a wrong column would pass.
4. No. It is a placeholder, because the file has no dates. The website leaves it out.
5. Not always. Look for warnings and risky notes, and check that it reached `DONE` and its `END` line.
