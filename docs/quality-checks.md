# Quality Checks

CI has no SAS, so it cannot run the programs. A log saved from a real SAS OnDemand run is the
proof that they work, and CI checks that the log is there, is clean and belongs to this code.

## What CI Fails On

| Check | Fails when |
| --- | --- |
| Log is there | `run_pipeline.sas` or a `tests/test_*.sas` program has no saved log |
| Log is for this code | A source file's SHA-256 in the log differs from the file in the repo, or the file is not in the repo |
| Log is complete | There is no `END` line, or the pipeline did not reach `DONE` |
| Messages | An `ERROR`, a `WARNING` or a note from the list below is not declared |
| Test cases | A test log has fewer `PASS` lines than the program has `%expect` calls |
| Input rows | A file did not load with the rows in `config/source_files.csv` |
| Results | A file in `results/data/` differs in rows or SHA-256 from its `OUTPUT` line in the log, or a file the log lists is missing |
| Source data | A file under `data/` is committed, a data file (CSV, Excel, SAS dataset, zip) is outside `config/` and `results/data/`, or a log shows a row of data |
| Small groups | A result file has a column that is not a group or a total, no `claims` column, or a group of fewer than 11 claims |
| Logins | Any file holds a login or a token, or a log holds a user ID |
| Source style | The SAS linter, header, path or shell-command checks fail, a macro is defined without `()`, a SAS line is over 120 characters, a name is over 32 characters, or a file in `src/macros/` does not match its macro or is not loaded |
| Docs, scripts and workflow | A link between docs is broken, or the Markdown, shell or workflow lint fails |

The source data, small group and login checks also run before each commit and inside `make sas-run`,
so they stop a problem before it reaches GitHub. SAS
itself is stricter: it leaves out groups of fewer than 11 members. The limit of 11 is the US Medicare
[cell size rule](https://www.hhs.gov/guidance/document/cms-cell-suppression-policy): a count of 1 to
10 could point to one person.

SAS itself compares each paid total with `config/datasets.csv`. A difference is an `ERROR` in the log.

A change to docs or CI alone needs no new run, because the hashes still match. A change to a
macro, `pipeline_config.sas`, `save_logs.sas` or a program needs one.

The log also shows the commit and the SAS release. They are there for a reader; CI relies on the
hashes, because a file edited in SAS Studio keeps the same commit. None of this stops someone who
edits a log on purpose. It catches forgotten, outdated and partial runs.

## Notes That Fail

SAS reports many data bugs as a `NOTE`, not an `ERROR`:

- `is uninitialized`
- `repeats of BY values`
- `values have been converted`
- `Missing values were generated`
- `Invalid data`, `Invalid argument`, `LOST CARD`
- `Division by zero`, `Mathematical operations could not be performed`
- `went to a new line`, `lines were truncated`, `W.D format was too small`
- `Cartesian product`
- `stopped processing this step`, `DATA STEP stopped`

If the message is intended, declare it in the program with its count:

```text
EXPECT-LOG: 1 NOTE Missing values were generated
```

## Notes to Read

CI prints these as `review:` lines and does not fail, because they are often correct: duplicate
keys deleted, rows left out for missing values, `requires remerging`, and data sets with 0
observations.

Also look at the run time and at row counts that change between steps.

## Where the Note List Comes From

- [PharmaSUG 2026, AP-011](https://pharmasug.org/proceedings/2026/AP/PharmaSUG-2026-AP-011.pdf)
- [PharmaSUG 2026, AP-267](https://pharmasug.org/proceedings/2026/AP/PharmaSUG-2026-AP-267.pdf)
- [SAS Global Forum 2016, 10240](https://support.sas.com/resources/papers/proceedings16/10240-2016.pdf)

The Cartesian product note and the split between failing and review are this project's choice.
