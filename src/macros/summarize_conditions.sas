/*
Purpose: Summarize what the members with each chronic condition cost.
Inputs:  claims= the fact table from build_star_schema.sas; conditions= dataset
         from stage_conditions.sas. Both with one or more clients in them.
Outputs: WORK.CONDITION_SUMMARY: one row per client and condition, highest cost
         per member first, and a row All members to compare with. A member with
         two conditions counts in both, so the rows do not add up to the claims.
         A client without conditions has no rows.
Usage:   %summarize_conditions(claims=dw.fact_claims, conditions=staging.member_condition)
*/
%macro summarize_conditions(claims=, conditions=);
  /* REMEMBER: add up the claims per member first. Joining claims to conditions
     and then counting members would need COUNT(DISTINCT) everywhere. */
  proc sql;
    create table work._member_totals as
      select client_id, member_id, count(*) as claims, sum(paid_amount) as paid_total
      from &claims.
      group by client_id, member_id;
    create table work._groups as
      select t.client_id, c.condition, t.claims, t.paid_total
        from work._member_totals as t
          inner join &conditions. as c
            on t.client_id = c.client_id and t.member_id = c.member_id
      union all
      select client_id, 'All members', claims, paid_total
        from work._member_totals
        where client_id in (select client_id from &conditions.);
    /* Position 6 is member_avg. */
    create table work.condition_summary as
      select client_id, condition,
             sum(claims) as claims format=12., count(*) as members format=12.,
             round(sum(paid_total), 0.01) as paid_total format=20.2,
             round(mean(paid_total), 0.000001) as member_avg format=20.6
      from work._groups
      group by client_id, condition
      order by 1, 6 desc, 2;
  quit;
  proc datasets library=work nolist nowarn;
    delete _member_totals _groups;
  quit;
%mend summarize_conditions;
