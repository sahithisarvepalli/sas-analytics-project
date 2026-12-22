/*
Purpose: Build the common claim, member and provider tables for all clients.
Inputs:  WORK.SOURCE_<client_id> from ingest_source_files.sas; RUN_DATE.
Outputs: data/processed/staging/: CLAIM, MEMBER and PROVIDER, with CLIENT_ID,
         and one NOTE per client with its totals. The paid total must match
         config/datasets.csv.
Usage:   Runs after ingest_source_files.sas in run_pipeline.sas. The tables are
         replaced only when every client passes.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro load_staging();
  %local i n n_claims n_members n_providers paid_total counts;
  %let n = 0;
  data _null_;
    set work.datasets end=last;
    call symputx(cats('client', _n_), client_id, 'L');
    call symputx(cats('expected', _n_), expected_paid_total, 'L');
    if last then call symputx('n', _n_, 'L');
  run;

  %do i = 1 %to &n.;
    %stage_client(source=work.source_&&client&i., claims=work.claim_&&client&i.,
      members=work.member_&&client&i., providers=work.provider_&&client&i.,
      as_of=&RUN_DATE.)
    %if %length(&STAGE_PROBLEM.) > 0 %then %do;
      %pipeline_fail(source=load_staging, message=&&client&i.: &STAGE_PROBLEM..)
      %return;
    %end;
    proc sql noprint;
      select count(*), put(sum(paid_amount), 20.2) into :n_claims trimmed, :paid_total trimmed
        from work.claim_&&client&i.;
      select count(*) into :n_members trimmed from work.member_&&client&i.;
      select count(*) into :n_providers trimmed from work.provider_&&client&i.;
    quit;
    /* Compare as text: both have two decimals. */
    %if "&paid_total." ne "&&expected&i." %then %do;
      %pipeline_fail(source=load_staging,
        message=&&client&i.: paid total is &paid_total. where config/datasets.csv expects &&expected&i..)
      %return;
    %end;
    %let counts = claims=&n_claims. members=&n_members. providers=&n_providers.;
    %put NOTE: [load_staging] PASS &&client&i.: &counts. paid_total=&paid_total.;
  %end;

  %make_folders(root=&PROJECT_ROOT., path=data/processed/staging)
  libname staging "&PROJECT_ROOT./data/processed/staging";
  data staging.claim;
    set %do i = 1 %to &n.; work.claim_&&client&i. %end; ;
  run;
  data staging.member;
    set %do i = 1 %to &n.; work.member_&&client&i. %end; ;
  run;
  data staging.provider;
    set %do i = 1 %to &n.; work.provider_&&client&i. %end; ;
  run;
%mend load_staging;

%load_staging()
