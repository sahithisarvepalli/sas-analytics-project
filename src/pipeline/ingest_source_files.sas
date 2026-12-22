/*
Purpose: Read each client's CSV into the common columns, as text.
Inputs:  data/raw/<client_id>/, config/datasets.csv, config/column_map.csv.
Outputs: WORK.SOURCE_<client_id>, and one NOTE per client with its row count.
Usage:   Runs after fetch_kaggle_data.sas in run_pipeline.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro ingest_source_files();
  %local i n rows_read;
  %read_config()
  %let n = 0;
  data _null_;
    set work.datasets end=last;
    call symputx(cats('client', _n_), client_id, 'L');
    call symputx(cats('file', _n_), source_file, 'L');
    call symputx(cats('rows', _n_), expected_rows, 'L');
    if last then call symputx('n', _n_, 'L');
  run;

  %do i = 1 %to &n.;
    %read_mapped_csv(client=&&client&i., path=&RAW_DIR./&&client&i../&&file&i.,
      out=work.source_&&client&i.)
    %if %length(&MAP_PROBLEM.) > 0 %then %do;
      %pipeline_fail(source=ingest_source_files, message=&&client&i. &&file&i.: &MAP_PROBLEM.)
      %return;
    %end;
    proc sql noprint;
      select count(*) into :rows_read trimmed from work.source_&&client&i.;
    quit;
    %if &rows_read. ne &&rows&i. %then %do;
      %pipeline_fail(source=ingest_source_files,
        message=&&client&i.: read &rows_read. rows where config/datasets.csv expects &&rows&i..)
      %return;
    %end;
    %put NOTE: [ingest_source_files] PASS &&client&i.: rows=&rows_read.;
  %end;
%mend ingest_source_files;

%ingest_source_files()
