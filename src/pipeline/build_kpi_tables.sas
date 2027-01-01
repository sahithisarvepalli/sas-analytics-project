/*
Purpose: Build the KPI and chart tables for all clients.
Inputs:  data/processed/dw/ from load_star_schema.sas, and MEMBER_CONDITION in
         data/processed/staging/.
Outputs: data/processed/kpi/: the tables of src/macros/summarize_claims.sas
         and summarize_conditions.sas, and one NOTE per client with its totals.
Usage:   Runs after load_star_schema.sas in run_pipeline.sas. The tables are
         replaced, all at once, only when they add up to the claims in the fact
         table and SAS reported no error. The conditions overlap, so they are not part of the
         sum check.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro build_kpi_tables();
  %summarize_claims(claims=dw.fact_claims, members=dw.dim_member, providers=dw.dim_provider)
  %if %length(&KPI_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=build_kpi_tables, message=&KPI_PROBLEM..)
    %return;
  %end;

  %summarize_conditions(claims=dw.fact_claims, conditions=staging.member_condition)

  /* KPI_PROBLEM stays blank when its own query fails, so check SYSCC too. */
  %if &syscc. > 4 %then %do;
    %pipeline_fail(source=build_kpi_tables,
      message=SAS reported an error (SYSCC=&syscc.)%str(,) so the saved tables were kept.)
    %return;
  %end;
  %replace_tables(in=work, out=kpi,
    tables=kpis monthly paid_to_billed network_summary diagnosis_summary
           provider_summary setting_summary condition_summary
           dash_headline dash_monthly dash_region_network dash_paid_to_billed_region)
  %if &PIPELINE_STATUS. ne OK %then %return;

  data _null_;
    set kpi.dash_headline;
    put 'NOTE: [build_kpi_tables] PASS ' client_id +(-1) ': ' claims= paid_total= paid_avg=;
  run;
%mend build_kpi_tables;

%build_kpi_tables()
