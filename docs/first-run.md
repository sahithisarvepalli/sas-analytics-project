# First Run

From a fresh computer to a passing SAS run. If a step fails, see
[troubleshooting.md](troubleshooting.md).

## Before You Start

- A free [SAS OnDemand for Academics](https://support.sas.com/en/software/ondemand-for-academics-support.html) account.
- Docker, and VS Code with the **Dev Containers** extension.
- Write access to this repo on GitHub, or your own fork.

You do not need a Kaggle account. The first run downloaded both files without a login. If Kaggle
ever asks for one, see
[If Kaggle Asks for a Login](setup-sas-ondemand.md#if-kaggle-asks-for-a-login).

## Steps

1. **Find your region.** Sign in to SAS OnDemand and open SAS Studio. The web address contains your
   region code, for example `apse1-2`. Copy all of it: `apse1` and `apse1-2` are different regions.
2. **Open the container.** Clone the repo, open it in VS Code and choose **Reopen in Container**.
   The first start takes a few minutes.
3. **Log in to SAS.** Open a new terminal (**Terminal > New Terminal**) and answer the questions.
   If none appear, run `make sas-login`. It works when you see:

   ```text
   Connected to SAS OnDemand, SAS 9.04.01M9P060525.
   ```

4. **Tell Git who you are**, with the name and email you use on GitHub:

   ```bash
   git config user.name "Your Name"
   git config user.email "you@example.com"
   ```

5. **Create a branch.** `make sas-run` never pushes to `main`.

   ```bash
   git switch -c feat/my-change
   ```

6. **Run it.** Commit any code you changed, then:

   ```bash
   make sas-run
   ```

## What a Good Run Shows

```text
Signing in to SAS OnDemand (region apse1-2)...
Copying <n> files to ~/sas-analytics-run...
Running the SAS tests and the pipeline. This can take a few minutes...
NOTE: [save_logs] tests/test_fetch_macros: 1 ERROR and 0 WARNING line(s).
NOTE: [save_logs] tests/test_staging: 0 ERROR and 0 WARNING line(s).
NOTE: [save_logs] tests/test_kpi_tables: 0 ERROR and 0 WARNING line(s).
NOTE: [save_logs] tests/test_star_schema: 0 ERROR and 0 WARNING line(s).
NOTE: [save_logs] tests/test_high_cost_model: 0 ERROR and 0 WARNING line(s).
NOTE: [save_logs] src/pipeline/run_pipeline: 0 ERROR and 0 WARNING line(s).
Pushed the logs and results to feat/my-change. CI checks them on the pull request.
```

The one `ERROR` is on purpose: that test checks that an error stops the pipeline. Any other `ERROR`
or `WARNING` stops the run before it commits.

## Next

- [CONTRIBUTING.md](../CONTRIBUTING.md): branches, commits and pull requests.
- [setup-sas-ondemand.md](setup-sas-ondemand.md): what `make sas-run` does, and running by hand.
