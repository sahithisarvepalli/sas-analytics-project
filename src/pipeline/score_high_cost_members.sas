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
  %local i n;
  %let n = 0;
  data _null_;
    set work.datasets end=last;
    call symputx(cats('client', _n_), client_id, 'L');
    if last then call symputx('n', _n_, 'L');
  run;

  %do i = 1 %to &n.;
    /* One row per member. In network means every claim was. */
    proc sql;
      create table work.model_members as
        select c.member_id, m.age, m.region as member_region, m.smoker,
               min(p.in_network) as in_network, count(*) as claims,
               round(sum(c.paid_amount), 0.01) as paid_total
        from staging.claim as c
          inner join staging.member as m
            on c.client_id = m.client_id and c.member_id = m.member_id
          inner join staging.provider as p
            on c.client_id = p.client_id and c.provider_id = p.provider_id
        where c.client_id = "&&client&i."
        group by c.member_id, m.age, m.region, m.smoker;
    quit;
    %fit_high_cost_model(data=work.model_members, out=work.client_evaluation)
    data work.client_evaluation;
      length client_id $ 32;
      set work.client_evaluation;
      client_id = "&&client&i.";
    run;
    data work.model_evaluation;
      set %if &i. > 1 %then work.model_evaluation; work.client_evaluation;
    run;
    %if %length(&MODEL_PROBLEM.) > 0 %then
      %put NOTE: [score_high_cost_members] No model for &&client&i.: &MODEL_PROBLEM..;
    %else
      %put NOTE: [score_high_cost_members] PASS &&client&i.: predictors=&MODEL_PREDICTORS.;
  %end;

  proc copy in=work out=kpi memtype=data;
    select model_evaluation;
  run;
  quit;
%mend score_high_cost_members;

libname staging "&PROJECT_ROOT./data/processed/staging";
libname kpi "&PROJECT_ROOT./data/processed/kpi";
%score_high_cost_members()
