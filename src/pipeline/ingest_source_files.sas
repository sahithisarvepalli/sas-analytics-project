/*
Purpose: Read each client's files into one table with the common columns, as
         text.
Inputs:  data/raw/<client_id>/ and the files in config/.
Outputs: WORK.SOURCE_<client_id>, one row per claim; WORK.COND_<client_id>, one
         row per member and chronic condition; and one NOTE per client with its
         row count.
Usage:   Runs after fetch_kaggle_data.sas in run_pipeline.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

/* Read one file and check its rows. Sets FILE_OK to 1 when it can be used. */
%macro ingest_file(f=, missing_text=);
  %local client file rows_read;
  %let FILE_OK = 0;
  %let client = &&file_client&f.;
  %let file = &&source_file&f.;
  %if &&file_role&f. ne claims and &&file_role&f. ne members %then %do;
    %pipeline_fail(source=ingest_source_files,
      message=&client. &file.: file_role in config/source_files.csv must be claims or members.)
    %return;
  %end;
  %read_mapped_csv(client=&client., role=&&file_role&f., path=&RAW_DIR./&client./&file.,
    out=work.file_&f., missing_text=&missing_text., place=&&place_of_service&f.)
  %if %length(&MAP_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=ingest_source_files, message=&client. &file.: &MAP_PROBLEM.)
    %return;
  %end;
  proc sql noprint;
    select count(*) into :rows_read trimmed from work.file_&f.;
  quit;
  %if &rows_read. ne &&expected_rows&f. %then %do;
    %pipeline_fail(source=ingest_source_files,
      message=&client. &file.: read &rows_read. rows where config/source_files.csv expects &&expected_rows&f..)
    %return;
  %end;
  %let FILE_OK = 1;
%mend ingest_file;

%macro ingest_client(client=, missing_text=);
  %local f claim_files member_file n_member_files rows_read FILE_OK;
  %let n_member_files = 0;
  %do f = 1 %to &N_FILES.;
    %if &&file_client&f. = &client. %then %do;
      %ingest_file(f=&f., missing_text=&missing_text.)
      %if &FILE_OK. ne 1 %then %return;
      %if &&file_role&f. = claims %then %let claim_files = &claim_files. work.file_&f.;
      %else %do;
        %let member_file = work.file_&f.;
        %let n_member_files = %eval(&n_member_files. + 1);
      %end;
    %end;
  %end;
  %if %length(&claim_files.) = 0 or &n_member_files. > 1 %then %do;
    %pipeline_fail(source=ingest_source_files,
      message=&client. needs a claims file and at most one members file in config/source_files.csv.)
    %return;
  %end;

  /* Number the rows again, because each file starts at 1. */
  data work.source_&client.(compress=yes);
    set &claim_files.;
    source_row = _n_;
  run;
  %if %length(&member_file.) > 0 %then %do;
    %join_member_file(claims=work.source_&client., members=&member_file.,
      out=work.source_&client.)
    %if %length(&JOIN_PROBLEM.) > 0 %then %do;
      %pipeline_fail(source=ingest_source_files, message=&client.: &JOIN_PROBLEM..)
      %return;
    %end;
  %end;
  %apply_value_map(client=&client., data=work.source_&client.)
  %if %length(&VALUE_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=ingest_source_files, message=&client.: &VALUE_PROBLEM..)
    %return;
  %end;
  %stage_conditions(client=&client., members=&member_file., out=work.cond_&client.)
  %if %length(&CONDITION_PROBLEM.) > 0 %then %do;
    %pipeline_fail(source=ingest_source_files, message=&client.: &CONDITION_PROBLEM..)
    %return;
  %end;
  proc sql noprint;
    select count(*) into :rows_read trimmed from work.source_&client.;
  quit;
  proc datasets library=work nolist nowarn;
    delete file_:;
  quit;
  %put NOTE: [ingest_source_files] PASS &client.: rows=&rows_read.;
%mend ingest_client;

%macro ingest_source_files();
  %local i;
  %read_config()
  %do i = 1 %to &N_CLIENTS.;
    %ingest_client(client=&&client_id&i., missing_text=&&missing_text&i.)
    %if &PIPELINE_STATUS. ne OK %then %return;
  %end;
%mend ingest_source_files;

%ingest_source_files()
