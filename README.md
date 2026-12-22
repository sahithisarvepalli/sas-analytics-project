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

## Documentation

- **SAS OnDemand Setup & Execution:** `docs/setup-sas-ondemand.md`
- **Python-to-SAS Logic Mapping:** `docs/python-to-sas-mapping.md`
- **Output Schemas & CI Contract:** `docs/output-contract.md`

---

## Related Repositories

- [`insurance-analytics-project`](https://github.com/sahithisarvepalli/insurance-analytics-project) — Original Python implementation (source of truth for inputs, logic, and output parity).
- [`sas-modernization-lab`](https://github.com/sahithisarvepalli/sas-modernization-lab) — Reference structure for running SAS OnDemand workflows with GitHub.
