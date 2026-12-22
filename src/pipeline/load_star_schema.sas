/*
Purpose: Build the star schema for all clients and check it before use.
Inputs:  data/processed/staging/ from load_staging.sas; RUN_DATE.
Outputs: data/processed/dw/: FACT_CLAIMS, DIM_MEMBER, DIM_PROVIDER, DIM_DATE
         and DW_CHECKS, and one NOTE with the row counts.
Usage:   Runs after export_results.sas in run_pipeline.sas. The tables are
         replaced only when every check passes, so a failed run keeps the
         last good ones.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro load_star_schema();
  %local n_claims n_members n_providers n_dates counts;
  %build_star_schema(claims=staging.claim, members=staging.member,
    providers=staging.provider, as_of=&RUN_DATE.)
  %check_star_schema(claims=staging.claim)

  %make_folders(root=&PROJECT_ROOT., path=data/processed/dw)
  libname dw "&PROJECT_ROOT./data/processed/dw";
  %replace_star_schema(out=dw)
  %if %length(&DW_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=load_star_schema, message=&DW_PROBLEM..)
    %return;
  %end;

  proc sql noprint;
    select count(*) into :n_claims trimmed from dw.fact_claims;
    select count(*) into :n_members trimmed from dw.dim_member;
    select count(*) into :n_providers trimmed from dw.dim_provider;
    select count(*) into :n_dates trimmed from dw.dim_date;
  quit;
  %let counts = claims=&n_claims. members=&n_members. providers=&n_providers. dates=&n_dates.;
  %put NOTE: [load_star_schema] PASS all clients: &counts.;
%mend load_star_schema;

libname staging "&PROJECT_ROOT./data/processed/staging";
%load_star_schema()
