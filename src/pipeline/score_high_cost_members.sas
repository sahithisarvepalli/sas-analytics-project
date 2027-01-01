/*
Purpose: Fit and test the high-cost model for each client.
Inputs:  data/processed/staging/ from load_staging.sas; config/.
Outputs: MODEL_EVALUATION in data/processed/kpi/: one row of scores per
         client, blank for a client too small to model, and one NOTE each. The
         prediction for each member is not saved.
Usage:   Runs after build_kpi_tables.sas and before export_results.sas in
         run_pipeline.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro score_high_cost_members();
  %local i;

  %read_config()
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
    %add_condition_flags(data=work.model_base, conditions=staging.member_condition,
      client=&&client_id&i., out=work.model_members)
    %fit_high_cost_model(data=work.model_members, out=work.client_evaluation,
      flags=&CONDITION_FLAGS.)
    /* Only 10% are high-cost, so flagging nobody is already 90% accurate:
       accuracy is not published. Under 0.6 the ranking is too close to guessing
       to pick members with, and the file says so. */
    data work.client_evaluation;
      length client_id $ 32 verdict $ 20;
      set work.client_evaluation(drop=accuracy_pct);
      client_id = "&&client_id&i.";
      if auc ne . and auc < 0.6 then verdict = 'Close to guessing';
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

%score_high_cost_members()
