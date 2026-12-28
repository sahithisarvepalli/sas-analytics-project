/*
Purpose: Fit and test the high-cost model for each client.
Inputs:  data/processed/staging/ from load_staging.sas; WORK.DATASETS.
Outputs: MODEL_EVALUATION in data/processed/kpi/: one row of scores per
         client, blank for a client too small to model, and one NOTE each. The
         prediction for each member is not saved.
Usage:   Runs after build_kpi_tables.sas and before export_results.sas in
         run_pipeline.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro score_high_cost_members();
  %local i j n_conditions flags;

  %do i = 1 %to &N_CLIENTS.;
    /* One row per member. In network means every claim was. */
    proc sql;
      create table work.model_base as
        select c.member_id, m.age, m.region as member_region, m.smoker,
               min(p.in_network) as in_network, count(*) as claims,
               round(sum(c.paid_amount), 0.01) as paid_total
        from staging.claim as c
          inner join staging.member as m
            on c.client_id = m.client_id and c.member_id = m.member_id
          inner join staging.provider as p
            on c.client_id = p.client_id and c.provider_id = p.provider_id
        where c.client_id = "&&client_id&i."
        group by c.member_id, m.age, m.region, m.smoker;
    quit;
    /* One column of 1 and 0 per condition. */
    proc sql noprint;
      select distinct condition into :condition1- from staging.member_condition
        where client_id = "&&client_id&i.";
    quit;
    %let n_conditions = &sqlobs.;
    %let flags =;
    proc sql;
      create table work.model_flags as
        select member_id, count(*) as n_conditions
          %do j = 1 %to &n_conditions.;
            , max(condition = "&&condition&j.") as has_condition&j.
          %end;
        from staging.member_condition
        where client_id = "&&client_id&i."
        group by member_id;
      create table work.model_members as
        select b.*
          %do j = 1 %to &n_conditions.;
            , coalesce(f.has_condition&j., 0) as has_condition&j.
          %end;
        from work.model_base as b
          left join work.model_flags as f on b.member_id = f.member_id;
    quit;
    %do j = 1 %to &n_conditions.;
      %let flags = &flags. has_condition&j.;
      %put NOTE: [score_high_cost_members] has_condition&j. is &&condition&j..;
    %end;
    %fit_high_cost_model(data=work.model_members, out=work.client_evaluation, flags=&flags.)
    data work.client_evaluation;
      length client_id $ 32;
      set work.client_evaluation;
      client_id = "&&client_id&i.";
    run;
    data work.model_evaluation;
      set %if &i. > 1 %then work.model_evaluation; work.client_evaluation;
    run;
    %if %length(&MODEL_PROBLEM.) > 0 %then
      %put NOTE: [score_high_cost_members] No model for &&client_id&i.: &MODEL_PROBLEM..;
    %else
      %put NOTE: [score_high_cost_members] PASS &&client_id&i.: predictors=&MODEL_PREDICTORS.;
  %end;

  proc copy in=work out=kpi memtype=data;
    select model_evaluation;
  run;
  quit;
%mend score_high_cost_members;

libname staging "&PROJECT_ROOT./data/processed/staging";
libname kpi "&PROJECT_ROOT./data/processed/kpi";
%score_high_cost_members()
