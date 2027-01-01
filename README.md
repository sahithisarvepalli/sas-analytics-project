# SAS Analytics Project

[![Validate](https://github.com/sahithisarvepalli/sas-analytics-project/actions/workflows/validate.yml/badge.svg?branch=main)](https://github.com/sahithisarvepalli/sas-analytics-project/actions/workflows/validate.yml?query=branch%3Amain)
[![Quality Gate Status](https://sonarcloud.io/api/project_badges/measure?project=sahithisarvepalli_sas-analytics-project&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=sahithisarvepalli_sas-analytics-project)
[![Security Rating](https://sonarcloud.io/api/project_badges/measure?project=sahithisarvepalli_sas-analytics-project&metric=security_rating)](https://sonarcloud.io/summary/new_code?id=sahithisarvepalli_sas-analytics-project)
[![Reliability Rating](https://sonarcloud.io/api/project_badges/measure?project=sahithisarvepalli_sas-analytics-project&metric=reliability_rating)](https://sonarcloud.io/summary/new_code?id=sahithisarvepalli_sas-analytics-project)
[![Maintainability Rating](https://sonarcloud.io/api/project_badges/measure?project=sahithisarvepalli_sas-analytics-project&metric=sqale_rating)](https://sonarcloud.io/summary/new_code?id=sahithisarvepalli_sas-analytics-project)
[![SAS 9.4](https://img.shields.io/badge/SAS-9.4-blue.svg)](docs/setup-sas-ondemand.md)

A config-driven SAS 9.4 pipeline that turns three public health-claims datasets into a checked star
schema, claims KPIs and a high-cost member model. Each input file is pinned by row count and SHA-256,
staged claims must match a paid total worked out outside SAS, and every KPI table must add back to
the fact table before it replaces the last good one. It runs in SAS OnDemand for Academics.

**See the results: [sahithisarvepalli.github.io/sas-analytics-project](https://sahithisarvepalli.github.io/sas-analytics-project/)**

```text
Kaggle ──► SAS OnDemand ──► logs and results in this repo ──► GitHub Actions
           runs the SAS     committed by make sas-run          checks them, draws the site
```

## Step by Step

**1. Kaggle: choose the data.** Three datasets are already set up:
[insurance](https://www.kaggle.com/datasets/mirichoi0218/insurance),
[healthcare](https://www.kaggle.com/datasets/prasad22/healthcare-dataset) and
[synthetic Medicare claims](https://www.kaggle.com/datasets/rohitrox/healthcare-provider-fraud-detection-analysis).
SAS downloads them in step 2. To add one, follow [Add or update a dataset](docs/add-or-update-a-dataset.md).

**2. SAS OnDemand: run the SAS code.**

- Once: clone the repo, open it in VS Code, choose **Reopen in Container**, open a new terminal and
  enter your SAS OnDemand login. [First run](docs/first-run.md) explains each step.
- Each time: on a branch, commit your changes and run:

  ```bash
  make sas-run
  ```

**3. Logs and results: let the command save them.** When its checks pass, `make sas-run` commits the
logs and results to your branch and pushes them. If it stops, nothing is committed: read the
message, fix the cause and run it again. [Troubleshooting](docs/troubleshooting.md) lists the common
ones.

**4. GitHub Actions: check and merge.** Run `make lint test validate`, open a pull request and wait
for the `validate` check to turn green. If it says a log is stale, go back to step 2.

GitHub Actions has no SAS and never recalculates anything. The Kaggle files stay in SAS OnDemand
and are never committed.

## Status

| Part | State |
| --- | --- |
| Kaggle download, CI checks, dev container, `make sas-run` | Working; logs in `results/logs/` |
| Shared claim, member and provider tables | Built; SAS checks claims and paid totals |
| KPI tables and result files | Built; every table must add up to the claims |
| Star schema | Built; replaced only when every key check passes |
| High-cost model | Built. AUC on members it has not seen: 0.95 for the insurance data, 0.50 for the healthcare data and 0.78 for the Medicare claims, where 0.5 is guessing |
| Dashboard and Excel workbooks | Built; `make site` draws them, GitHub Pages shows them |

## What the Data Can and Cannot Show

- **Paid amount** is the one amount in each file: insurance charges for `client_a`, the billing
  amount for `client_b` and the reimbursed amount for `client_c`. Its totals reconcile to
  `config/datasets.csv`. Ages come from the files too.
- **Billed and allowed amounts** are in none of the files, so they are 0 and paid-to-billed is blank
  for every client. `client_a` and `client_b` also have no diagnosis code, provider or network
  status, so those reports show one default row. `client_a` has no service date, and the region of
  `client_b` is the hospital name.
- **No member months**: members come from claims, so "per member" means per member with a claim.
  PMPM and prevalence cannot be worked out yet.

## Documentation

| Guide | Read it for |
| --- | --- |
| [Beginner guide](docs/beginner-guide.md) | New here? The whole project from the basics, following one claim through every step |
| [First run](docs/first-run.md) | Every step from a fresh computer to a passing SAS run |
| [Add or update a dataset](docs/add-or-update-a-dataset.md) | What to put in `config/`, and where to find it |
| [Contributing](CONTRIBUTING.md) | Branches, commits, pull requests, when to run SAS again |
| [Dev container](docs/devcontainer.md) | Setup, tools, the SAS login and SASPy in VS Code |
| [Running in SAS OnDemand](docs/setup-sas-ondemand.md) | `make sas-run`, running by hand |
| [Troubleshooting](docs/troubleshooting.md) | `make sas-login`, `make sas-check`, regions, error messages |
| [SAS execution options](docs/sas-execution-options.md) | What we compared and why we chose SASPy |
| [Data sources](docs/data-sources.md) | Where each dataset comes from, its license, what is left out |
| [Architecture](docs/architecture.md) | Programs, data flow, the model, the site |
| [Star schema](docs/star-schema.md) | What it is, our tables, an example query |
| [Python to SAS mapping](docs/python-to-sas-mapping.md) | Which program replaces which Python part |
| [Quality checks](docs/quality-checks.md) | What CI fails on |
| [Output contract](docs/output-contract.md) | Files a run hands back |

## Credits

The data, business rules and output files follow
[`insurance-analytics-project`](https://github.com/sahithisarvepalli/insurance-analytics-project),
rebuilt here in SAS.

The analysis in this repository is generated by SAS® software, using SAS OnDemand for Academics.
This is a non-commercial learning project, not affiliated with SAS Institute Inc.

The code is under the [MIT License](LICENSE). The Kaggle datasets keep their
[own licenses](docs/data-sources.md).
