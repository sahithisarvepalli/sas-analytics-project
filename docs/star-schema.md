# Star Schema

A star schema arranges tables for reporting. One **fact** table in the middle holds what happened and
the numbers to add up. The **dimension** tables around it say who, where and when.

```mermaid
erDiagram
    dim_member   ||--o{ fact_claims : "client_id, member_id"
    dim_provider ||--o{ fact_claims : "client_id, provider_id"
    dim_date     ||--o{ fact_claims : "date_key"
```

Each claim points to one member, one provider and one date. One member can have many claims.

## Is It a Standard?

Not a formal one, such as an ISO standard. It is a common industry practice, made popular by Ralph
Kimball's book *The Data Warehouse Toolkit*, and it works in SAS and in most databases and reporting
tools.

## Our Tables

`src/pipeline/load_star_schema.sas` builds them in `data/processed/dw/`, which stays in SAS OnDemand.
The KPI tables are summed from them.

| Table | One row per | Key | Holds |
| --- | --- | --- | --- |
| `fact_claims` | Claim | `client_id`, `claim_id` | Amounts, codes, and the keys of the other tables |
| `dim_member` | Member | `client_id`, `member_id` | Birth date, gender, region, age band |
| `dim_provider` | Provider | `client_id`, `provider_id` | Specialty, network, region |
| `dim_date` | Day | `date_key` | Year, quarter, month, weekday |

## Example Query

Paid total by region and quarter. Run it in SAS Studio after `make sas-run`. If you ran the
pipeline by hand, change `sas-analytics-run` to `sas-analytics-project`:

```sas
libname dw "%sysget(HOME)/sas-analytics-run/data/processed/dw" access=readonly;

proc sql;
  select m.region, d.year, d.quarter,
         count(*) as claims,
         sum(f.paid_amount) as paid_total format=comma20.2
    from dw.fact_claims as f
      inner join dw.dim_member as m
        on f.client_id = m.client_id and f.member_id = m.member_id
      inner join dw.dim_date as d
        on f.date_key = d.date_key
    where f.client_id = 'client_a'
    group by m.region, d.year, d.quarter
    order by paid_total desc;
quit;
```

The totals should match `results/data/client_a/monthly.csv`: every `client_a` claim is in January
2023, so each region has one row. To group by age band instead, use `m.age_band`. The fact table
does not change.

## Key Points

- **Decide what one row means first.** Here a fact row is one claim. Every amount must fit that.
- **Facts are numbers you add up. Dimensions are what you group or filter by.**
- **Each dimension key must be unique.** If a member appears twice, a join counts that member's claims
  twice and the totals are too high.
- **Every key in the fact table needs a match.** An inner join silently drops a claim without one.
- **A date table** gives every report the same quarters and month names, and includes days without
  claims.
- **Star or snowflake?** A snowflake schema splits dimensions further, such as region into its own
  table. A star needs fewer joins, so it is simpler to query.
- **Keys here come from the source data.** Many warehouses create their own (surrogate keys) so they
  can keep a member's history when a detail changes. We rebuild all tables on every run and keep no
  history.

The pipeline checks the keys before it replaces the tables. See
[Architecture](architecture.md#the-star-schema).
