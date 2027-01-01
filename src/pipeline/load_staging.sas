/*
Purpose: Build the common claim, member and provider tables for all clients.
Inputs:  WORK.SOURCE_<client_id> and WORK.COND_<client_id> from
         ingest_source_files.sas, in the same session; RUN_DATE, or data_as_of in
         config/datasets.csv for a client that has one.
Outputs: data/processed/staging/: CLAIM, MEMBER, PROVIDER and MEMBER_CONDITION,
         with CLIENT_ID, and one NOTE per client with its totals and the counts of
         repeated rows, negative amounts and conflicting details. The paid
         total must match config/datasets.csv.
Usage:   Runs after ingest_source_files.sas in run_pipeline.sas. The tables are
         replaced, all at once, only when every client passes and SAS reported
         no error.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro load_staging();
  %local i as_of n_claims n_members n_providers paid_total counts;

  %read_config()
  %do i = 1 %to &N_CLIENTS.;
    /* Old claims need their own date, or every member would be years too old. */
    %let as_of = &&data_as_of&i.;
    %if %length(&as_of.) = 0 %then %let as_of = &RUN_DATE.;
    %stage_client(source=work.source_&&client_id&i., claims=work.claim_&&client_id&i.,
      members=work.member_&&client_id&i., providers=work.provider_&&client_id&i.,
      as_of=&as_of.)
    %if %length(&STAGE_PROBLEM.) > 0 %then %do;
      %pipeline_fail(source=load_staging, message=&&client_id&i.: &STAGE_PROBLEM..)
      %return;
    %end;
    proc sql noprint;
      select count(*), put(sum(paid_amount), 20.2) into :n_claims trimmed, :paid_total trimmed
        from work.claim_&&client_id&i.;
      select count(*) into :n_members trimmed from work.member_&&client_id&i.;
      select count(*) into :n_providers trimmed from work.provider_&&client_id&i.;
    quit;
    /* Compare as text: both have two decimals. */
    %if "&paid_total." ne "&&expected_paid_total&i." %then %do;
      %pipeline_fail(source=load_staging,
        message=&&client_id&i.: paid total is &paid_total. where config/datasets.csv expects &&expected_paid_total&i..)
      %return;
    %end;
    %let counts = claims=&n_claims. members=&n_members. providers=&n_providers.;
    %put NOTE: [load_staging] PASS &&client_id&i.: &counts. paid_total=&paid_total. &STAGE_CHECKS.;
  %end;

  /* A SAS error above can leave a client's tables half built while every check
     still reads as passed. Keep the saved tables instead. */
  %if &syscc. > 4 %then %do;
    %pipeline_fail(source=load_staging,
      message=SAS reported an error (SYSCC=&syscc.)%str(,) so the saved tables were kept.)
    %return;
  %end;
  data work.claim;
    set %do i = 1 %to &N_CLIENTS.; work.claim_&&client_id&i. %end; ;
  run;
  data work.member;
    set %do i = 1 %to &N_CLIENTS.; work.member_&&client_id&i. %end; ;
  run;
  data work.provider;
    set %do i = 1 %to &N_CLIENTS.; work.provider_&&client_id&i. %end; ;
  run;
  data work.member_condition;
    set %do i = 1 %to &N_CLIENTS.; work.cond_&&client_id&i. %end; ;
  run;
  %replace_tables(in=work, out=staging, tables=claim member provider member_condition)
%mend load_staging;

%load_staging()
