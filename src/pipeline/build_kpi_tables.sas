/*
Purpose: Build the KPI and chart tables for all clients.
Inputs:  data/processed/dw/ from load_star_schema.sas.
Outputs: data/processed/kpi/: the tables of src/macros/summarize_claims.sas,
         and one NOTE per client with its totals.
Usage:   Runs after load_star_schema.sas in run_pipeline.sas. The tables are
         replaced only when they all add up to the claims in the fact table.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro build_kpi_tables();
  %summarize_claims(claims=dw.fact_claims, members=dw.dim_member, providers=dw.dim_provider)
  %if %length(&KPI_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=build_kpi_tables, message=&KPI_PROBLEM..)
    %return;
  %end;

  %make_folders(root=&PROJECT_ROOT., path=data/processed/kpi)
  libname kpi "&PROJECT_ROOT./data/processed/kpi";
  proc copy in=work out=kpi memtype=data;
    select kpis monthly paid_to_billed network_summary diagnosis_summary
           dash_headline dash_monthly dash_region_network dash_paid_to_billed_region;
  run;
  quit;

  data _null_;
    set kpi.dash_headline;
    put 'NOTE: [build_kpi_tables] PASS ' client_id +(-1) ': ' claims= paid_total= paid_avg=;
  run;
%mend build_kpi_tables;

libname dw "&PROJECT_ROOT./data/processed/dw";
%build_kpi_tables()
