# SAS Analytics Project

A SAS implementation of the analytical workflows from [`insurance-analytics-project`](https://github.com/sahithisarvepalli/insurance-analytics-project). This repository replicates the same input datasets, business logic, output schemas, and automated visualizations—replacing Python data processing with modular **SAS programming** executed in **SAS OnDemand for Academics**.

The repository structure and SAS OnDemand execution workflow follow the patterns established in [`sas-modernization-lab`](https://github.com/sahithisarvepalli/sas-modernization-lab).

---

## Architecture Overview

```text
Inputs (CSV/Data)  ──►  SAS OnDemand for Academics  ──►  Outputs & Logs (committed)  ──►  GitHub Actions CI (Visualization)
                        (Base SAS, PROC SQL, Macros)      (Matched to Python schema)        (Builds charts/reports only)
```

1. **Inputs:** Same source datasets and schemas as `insurance-analytics-project`.
2. **SAS Execution Layer:** All transformations, aggregations, KPIs, and business rules live in `.sas` programs run in SAS OnDemand.
3. **Result Sync:** Verified output datasets and run logs are committed back to this repository.
4. **CI Visualization Layer:** GitHub Actions consumes the committed SAS outputs to generate visualizations and reports without re-running business logic in Python.

---

## Status

| Part | State |
| --- | --- |
| Repo layout, CI checks, SAS OnDemand programs, Kaggle download | Written; first SAS OnDemand run pending |
| KPI files, star schema, high-cost model, dashboard | Planned, not built yet |

## Quick Start

1. In SAS OnDemand, submit `ondemand/get_repo.sas`, `check_setup.sas`, `save_logs.sas` and
   `zip_results.sas`, in that order.
2. Unzip the download in your clone and commit `results/logs/`. Steps:
   [docs/setup-sas-ondemand.md](docs/setup-sas-ondemand.md).
3. Before pushing: `make install`, then `make lint test validate`.

SAS downloads the Kaggle files itself. They stay in SAS OnDemand and are never committed.

---

## Documentation

- **Architecture and Data Flow:** [docs/architecture.md](docs/architecture.md)
- **SAS OnDemand Setup & Execution:** [docs/setup-sas-ondemand.md](docs/setup-sas-ondemand.md)
- **Python-to-SAS Logic Mapping:** [docs/python-to-sas-mapping.md](docs/python-to-sas-mapping.md)
- **Quality Checks:** [docs/quality-checks.md](docs/quality-checks.md)
- **Output Schemas & CI Contract:** [docs/output-contract.md](docs/output-contract.md)

---

## Related Repositories

- [`insurance-analytics-project`](https://github.com/sahithisarvepalli/insurance-analytics-project) — Original Python implementation (source of truth for inputs, logic, and output parity).
- [`sas-modernization-lab`](https://github.com/sahithisarvepalli/sas-modernization-lab) — Reference structure for running SAS OnDemand workflows with GitHub.
