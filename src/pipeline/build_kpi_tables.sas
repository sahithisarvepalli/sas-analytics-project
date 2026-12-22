/*
Purpose: Build the KPI and chart tables for all clients.
Inputs:  data/processed/staging/ from load_staging.sas.
Outputs: data/processed/kpi/: the tables of src/macros/summarize_claims.sas,
         and one NOTE per client with its totals.
Usage:   Runs after load_staging.sas in run_pipeline.sas. The tables are
         replaced only when they all add up to the staged claims.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro build_kpi_tables();
  %summarize_claims(claims=staging.claim, members=staging.member, providers=staging.provider)
  %if %length(&KPI_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=build_kpi_tables, message=&KPI_PROBLEM..)
    %return;
  %end;

  %make_folders(root=&PROJECT_ROOT., path=data/processed/kpi)
  libname kpi "&PROJECT_ROOT./data/processed/kpi";
  proc copy in=work out=kpi memtype=data;
    select kpis monthly loss_ratio network_summary diagnosis_summary
           dash_headline dash_monthly dash_region_network dash_loss_ratio_region;
  run;
  quit;

  data _null_;
    set kpi.dash_headline;
    put 'NOTE: [build_kpi_tables] PASS ' client_id +(-1) ': ' claims= paid_total= paid_avg=;
  run;
%mend build_kpi_tables;

libname staging "&PROJECT_ROOT./data/processed/staging";
%build_kpi_tables()
