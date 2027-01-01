/*
Purpose: Check the star schema before it replaces the last good one.
Inputs:  WORK.FACT_CLAIMS, DIM_MEMBER, DIM_PROVIDER and DIM_DATE from
         build_star_schema.sas; claims= the staged claims they came from.
Outputs: WORK.DW_CHECKS: one row per check with its number of failures.
         Global DW_PROBLEM: blank only when every check ran and found 0
         failures. A SAS error in the step so far, such as in
         build_star_schema.sas or here, counts as a failed check.
Usage:   %check_star_schema(claims=staging.claim)
*/
%macro check_star_schema(claims=);
  %global DW_PROBLEM;
  %let DW_PROBLEM =;
  proc sql noprint;
    /* REMEMBER: in a SAS join a missing key matches a missing key, unlike NULL
       in a database. IS MISSING on the right side catches both cases here. */
    create table work.dw_checks as
      select 'claims missing or changed in the fact table' as check_name length=60,
             count(*) as failures
        from &claims. as c
          left join work.fact_claims as f
            on c.client_id = f.client_id and c.claim_id = f.claim_id
        where f.claim_id is missing or f.paid_amount ne c.paid_amount
      union all
      select 'duplicate claim keys', count(*)
        from (select client_id, claim_id from work.fact_claims
                group by client_id, claim_id having count(*) > 1)
      union all
      select 'duplicate member keys', count(*)
        from (select client_id, member_id from work.dim_member
                group by client_id, member_id having count(*) > 1)
      union all
      select 'duplicate provider keys', count(*)
        from (select client_id, provider_id from work.dim_provider
                group by client_id, provider_id having count(*) > 1)
      union all
      select 'claims without a member', count(*)
        from work.fact_claims as f
          left join work.dim_member as m
            on f.client_id = m.client_id and f.member_id = m.member_id
        where m.member_id is missing
      union all
      select 'claims without a provider', count(*)
        from work.fact_claims as f
          left join work.dim_provider as p
            on f.client_id = p.client_id and f.provider_id = p.provider_id
        where p.provider_id is missing
      union all
      select 'claims without a date', count(*)
        from work.fact_claims as f
          left join work.dim_date as d on f.date_key = d.date_key
        where d.date_key is missing;
    select catx(' ', failures, check_name) into :DW_PROBLEM separated by ' and '
      from work.dw_checks
      where failures > 0;
  quit;
  /* REMEMBER: a check that could not run finds nothing, so its flag must not
     read as passed. SYSCC is reset when the step starts (run_pipeline.sas). */
  %if &syscc. > 4 %then
    %let DW_PROBLEM = SAS reported an error before the checks finished (SYSCC=&syscc.);
%mend check_star_schema;
