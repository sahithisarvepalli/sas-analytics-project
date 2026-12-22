/*
Purpose: Download each client's Kaggle dataset, take the CSV out of the zip
         and check its columns and row count.
Inputs:  config/datasets.csv; Kaggle over HTTPS. If Kaggle asks for a login,
         kaggle.json in the SAS OnDemand home folder (never in the repo).
Outputs: data/raw/<client_id>/<source_file>, git-ignored, and one NOTE per
         file with its row count and SHA-256.
Usage:   Runs as the first step of run_pipeline.sas. A file that is already
         there is checked, not downloaded again; to replace it, submit
         %let FORCE_DOWNLOAD = 1; first. If Kaggle is unreachable, upload the
         CSV to sas-analytics-run/data/raw/<client_id>/ in SAS Studio and
         run again.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

/* Get one zip: without a login first, then with kaggle.json if refused.
   Sets ZIP_OK to 1 only when the response really is a zip file. */
%macro get_kaggle_zip(url=, zip=);
  %let ZIP_OK = 0;
  %download_file(url=&url., out=&zip.)
  %if &DOWNLOAD_IS_ZIP. = 1 %then %do;
    %let ZIP_OK = 1;
    %return;
  %end;
  %put NOTE: [fetch_kaggle_data] No zip without a login (HTTP &DOWNLOAD_HTTP_STATUS.).;

  %if not %sysfunc(fileexist(&KAGGLE_LOGIN_FILE.)) %then %do;
    %pipeline_fail(source=fetch_kaggle_data,
      message=Kaggle needs a login. Upload kaggle.json to your SAS OnDemand home folder and run again.)
    %return;
  %end;
  %read_kaggle_login(file=&KAGGLE_LOGIN_FILE., out=work.kaggle_login)
  %download_file(url=&url., out=&zip., login=work.kaggle_login)
  proc datasets library=work nolist nowarn;
    delete kaggle_login;
  quit;
  %if &DOWNLOAD_IS_ZIP. = 1 %then %let ZIP_OK = 1;
  %else %pipeline_fail(source=fetch_kaggle_data,
    message=Download with the login failed too (HTTP &DOWNLOAD_HTTP_STATUS.). Upload the CSV by hand instead.);
%mend get_kaggle_zip;

%macro fetch_client_file(client=, owner=, dataset=, version=, file=, rows=, columns=);
  %local folder path url downloaded ZIP_OK fref rc;
  %let folder = &RAW_DIR./&client.;
  %let path = &folder./&file.;
  %let downloaded = 0;

  %if &FORCE_DOWNLOAD. = 1 or not %sysfunc(fileexist(&path.)) %then %do;
    %let url = https://www.kaggle.com/api/v1/datasets/download/&owner./&dataset.;
    %if %length(&version.) > 0 %then %let url = &url.?datasetVersionNumber=&version.;
    %get_kaggle_zip(url=&url., zip=%sysfunc(pathname(work))/&client..zip)
    %if &ZIP_OK. ne 1 %then %return;
    %make_folders(root=&PROJECT_ROOT., path=data/raw/&client.)
    %extract_from_zip(zip=%sysfunc(pathname(work))/&client..zip, member=&file., out=&path.)
    %if &EXTRACT_OK. ne 1 %then %do;
      %pipeline_fail(source=fetch_kaggle_data, message=&file. is not in the zip from Kaggle.)
      %return;
    %end;
    %let downloaded = 1;
  %end;
  %else %put NOTE: [fetch_kaggle_data] &client.: &file. is already in data/raw, not downloaded.;

  %check_csv_file(path=&path., columns=&columns., rows=&rows.)
  %if %length(&CSV_PROBLEM.) > 0 %then %do;
    /* Do not leave a bad download behind: the next run would keep it. */
    %if &downloaded. = 1 %then %do;
      %let fref = _bad;
      %let rc = %sysfunc(filename(fref, &path.));
      %let rc = %sysfunc(fdelete(&fref.));
      %let rc = %sysfunc(filename(fref));
    %end;
    %pipeline_fail(source=fetch_kaggle_data, message=&client. &file.: &CSV_PROBLEM.)
    %return;
  %end;
  %put NOTE: [fetch_kaggle_data] PASS &client.: &file. rows=&CSV_ROWS. sha256=&CSV_SHA256.;
%mend fetch_client_file;

%macro fetch_kaggle_data;
  %local i n saved_options;
  %if &PIPELINE_STATUS. ne OK %then %return;
  /* Macro tracing would print the login in the log, so it is off here even
     when PIPELINE_DEBUG=1. */
  %let saved_options = %sysfunc(getoption(mprint)) %sysfunc(getoption(mlogic))
                       %sysfunc(getoption(symbolgen));
  options nomprint nomlogic nosymbolgen;

  %let n = 0;
  data _null_;
    infile "&PROJECT_ROOT./config/datasets.csv" dsd firstobs=2 truncover end=last;
    length client_id $ 32 client_name $ 80 kaggle_owner kaggle_dataset $ 100
           dataset_version $ 10 source_file $ 100 expected_rows $ 12
           required_columns $ 500;
    input client_id client_name kaggle_owner kaggle_dataset dataset_version
          source_file expected_rows required_columns;
    if client_id ne ' ' then do;
      n + 1;
      call symputx(cats('client', n), client_id, 'L');
      call symputx(cats('owner', n), kaggle_owner, 'L');
      call symputx(cats('dataset', n), kaggle_dataset, 'L');
      call symputx(cats('version', n), dataset_version, 'L');
      call symputx(cats('file', n), source_file, 'L');
      call symputx(cats('rows', n), expected_rows, 'L');
      call symputx(cats('columns', n), compress(required_columns, '0D'x), 'L');
    end;
    if last then call symputx('n', n, 'L');
  run;

  %if &n. = 0 %then
    %pipeline_fail(source=fetch_kaggle_data, message=config/datasets.csv has no datasets.);
  %do i = 1 %to &n.;
    %fetch_client_file(client=&&client&i., owner=&&owner&i., dataset=&&dataset&i.,
      version=&&version&i., file=&&file&i., rows=&&rows&i., columns=&&columns&i.)
  %end;
  options &saved_options.;
%mend fetch_kaggle_data;

%fetch_kaggle_data()
