# SAS Execution Options

How to prove on GitHub that the SAS code works, when GitHub has no SAS.

**Decision:** a person runs `make sas-run`. It runs the code in SAS OnDemand through SASPy, brings
back the logs and results, checks them and pushes them. CI checks them again.

## What We Compared

| Option | Work per run | Verdict |
| --- | --- | --- |
| **SASPy from your computer** | One command | **Chosen.** The login stays on your computer |
| By hand in SAS Studio | Submit four programs, then download, unzip and commit | Kept as the fallback; tedious and easy to get wrong |
| GitHub Actions signs in to SAS OnDemand | None | Rejected: GitHub would hold the SAS password, and every push would start a session |
| GitHub runner on your computer | None while it is on | Rejected: GitHub [recommends these only for private repos](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners) |
| Jenkins | None | Rejected: free, but it needs its own machine with licensed SAS |
| CI checks SAS style only | None | Kept as an extra check; it does not show that the code runs |

## Why SASPy

- SAS maintains it and [documents it for SAS OnDemand](https://support.sas.com/ondemand/saspy.html).
- One command replaces the copy, zip and commit steps, so none is forgotten.
- A run starts only when someone needs it. SAS OnDemand is for learning, and SAS
  [can end sessions beyond reasonable use](https://communities.sas.com/t5/SAS-Communities-Library/What-are-the-permitted-uses-of-SAS-OnDemand-for-Academics/m-p/766910).

## What Others Do

- Teams with licensed SAS run tests from a pipeline on their own machine, for example
  [with Jenkins](https://communities.sas.com/t5/SAS-Communities-Library/Automate-SAS-9-Code-Unit-Tests-in-a-DevOps-Pipeline-with-Jenkins/m-p/681410).
- GitHub Actions without SAS checks style, as in
  [SAS's linting example](https://blogs.sas.com/content/subconsciousmusings/2025/05/30/automatic-linting-of-sas-code-with-sasjs).
- We found no published standard for SAS OnDemand with GitHub. Committing logs that CI checks is
  this project's own design.

## Limits

- Someone has to run the command after each SAS change. CI stays red until they do.
- The log checks catch forgotten, outdated and partial runs, not a log edited on purpose. See
  [quality-checks.md](quality-checks.md).
- SAS's permitted-use page does not mention automated sign-ins. Read the license agreement before
  moving this into GitHub Actions.
