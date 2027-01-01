/*
Purpose: Download each client's Kaggle dataset, take its files out of the
         zip and check their row counts and SHA-256. The columns are checked by
         ingest_source_files.sas.
Inputs:  config/datasets.csv and config/source_files.csv; Kaggle over
         HTTPS. If Kaggle asks for a login, kaggle.json in the SAS OnDemand home
         folder (never in the repo).
Outputs: data/raw/<client_id>/<source_file>, git-ignored, and one NOTE per
         file with its row count and SHA-256.
Usage:   Runs as the first step of run_pipeline.sas. A file that is already
         there is checked, not downloaded again; to replace it, submit
         %let FORCE_DOWNLOAD = 1; first. If Kaggle is unreachable, upload the
         CSV to data/raw/<client_id>/ in SAS Studio and run again.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

/* Download once, and up to twice more while Kaggle is busy (HTTP 429 or 5xx).
   Sets DOWNLOAD_BUSY to 1 when the last try was still busy. No answer at all is
   a SAS error, which fails the step anyway, so it is not tried again. */
%macro download_with_retry(url=, zip=, login=);
  %global DOWNLOAD_BUSY;
  %local attempt rc;
  %let DOWNLOAD_BUSY = 1;
  %do attempt = 1 %to 3;
    %if &DOWNLOAD_BUSY. = 1 %then %do;
      %if &attempt. > 1 %then %let rc = %sysfunc(sleep(%eval(15 * (&attempt. - 1)), 1));
      %download_file(url=&url., out=&zip., login=&login.)
      %let DOWNLOAD_BUSY = %eval(&DOWNLOAD_IS_ZIP. = 0
        and (&DOWNLOAD_HTTP_STATUS. = 429 or &DOWNLOAD_HTTP_STATUS. >= 500));
      %if &DOWNLOAD_BUSY. = 1 %then
        %put NOTE: [fetch_kaggle_data] Kaggle is busy (HTTP &DOWNLOAD_HTTP_STATUS.), attempt &attempt. of 3.;
    %end;
  %end;
%mend download_with_retry;

/* Get one zip: without a login first, then with kaggle.json if refused. Both
   requests wait and try again while Kaggle is busy: a login would not help.
   Sets ZIP_OK to 1 only when the response really is a zip file. */
%macro get_kaggle_zip(url=, zip=);
  %let ZIP_OK = 0;
  %download_with_retry(url=&url., zip=&zip.)
  %if &DOWNLOAD_IS_ZIP. = 1 %then %do;
    %let ZIP_OK = 1;
    %return;
  %end;
  %if &DOWNLOAD_BUSY. = 1 %then %do;
    %pipeline_fail(source=fetch_kaggle_data,
      message=Kaggle is busy (HTTP &DOWNLOAD_HTTP_STATUS.). Run again later.)
    %return;
  %end;
  %put NOTE: [fetch_kaggle_data] No zip without a login (HTTP &DOWNLOAD_HTTP_STATUS.).;

  %if not %sysfunc(fileexist(&KAGGLE_LOGIN_FILE.)) %then %do;
    %pipeline_fail(source=fetch_kaggle_data,
      message=Kaggle needs a login. Upload kaggle.json to your SAS OnDemand home folder and run again.)
    %return;
  %end;
  %read_kaggle_login(file=&KAGGLE_LOGIN_FILE., out=work.kaggle_login)
  %download_with_retry(url=&url., zip=&zip., login=work.kaggle_login)
  proc datasets library=work nolist nowarn;
    delete kaggle_login;
  quit;
  %if &DOWNLOAD_IS_ZIP. = 1 %then %let ZIP_OK = 1;
  %else %if &DOWNLOAD_BUSY. = 1 %then %pipeline_fail(source=fetch_kaggle_data,
    message=Kaggle is busy (HTTP &DOWNLOAD_HTTP_STATUS.). Run again later.);
  %else %pipeline_fail(source=fetch_kaggle_data,
    message=Download with the login failed too (HTTP &DOWNLOAD_HTTP_STATUS.). Upload the CSV by hand instead.);
%mend get_kaggle_zip;

/* Get every file of one client. The zip holds them all, so it is downloaded once. */
%macro fetch_client_files(client=, owner=, dataset=, version=);
  %local f file folder path url zip have_zip downloaded ZIP_OK fref rc;
  %let folder = &RAW_DIR./&client.;
  %let zip = %sysfunc(pathname(work))/&client..zip;
  %let have_zip = 0;

  %do f = 1 %to &N_FILES.;
    %if &&file_client&f. = &client. %then %do;
      %let file = &&source_file&f.;
      %let path = &folder./&file.;
      %let downloaded = 0;

      %if &FORCE_DOWNLOAD. = 1 or not %sysfunc(fileexist(&path.)) %then %do;
        %if &have_zip. = 0 %then %do;
          %let url = https://www.kaggle.com/api/v1/datasets/download/&owner./&dataset.;
          %if %length(&version.) > 0 %then %let url = &url.?datasetVersionNumber=&version.;
          %get_kaggle_zip(url=&url., zip=&zip.)
          %if &ZIP_OK. ne 1 %then %return;
          %let have_zip = 1;
          %make_folders(root=&PROJECT_ROOT., path=data/raw/&client.)
        %end;
        %extract_from_zip(zip=&zip., member=&file., out=&path.)
        %if &EXTRACT_OK. ne 1 %then %do;
          %pipeline_fail(source=fetch_kaggle_data, message=&file. is not in the zip from Kaggle.)
          %return;
        %end;
        %let downloaded = 1;
      %end;
      %else %put NOTE: [fetch_kaggle_data] &client.: &file. is already in data/raw, not downloaded.;

      %check_csv_file(path=&path., rows=&&expected_rows&f., sha256=&&sha256&f.)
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
    %end;
  %end;
%mend fetch_client_files;

%macro fetch_kaggle_data();
  %local i saved_options;
  %if &PIPELINE_STATUS. ne OK %then %return;
  /* Macro tracing would print the login in the log, so it is off here even
     when PIPELINE_DEBUG=1. */
  %let saved_options = %sysfunc(getoption(mprint)) %sysfunc(getoption(mlogic))
                       %sysfunc(getoption(symbolgen));
  options nomprint nomlogic nosymbolgen;

  %read_config()

  %if &N_CLIENTS. = 0 %then
    %pipeline_fail(source=fetch_kaggle_data, message=config/datasets.csv has no datasets.);
  %do i = 1 %to &N_CLIENTS.;
    %fetch_client_files(client=&&client_id&i., owner=&&kaggle_owner&i.,
      dataset=&&kaggle_dataset&i., version=&&dataset_version&i.)
  %end;
  options &saved_options.;
%mend fetch_kaggle_data;

%fetch_kaggle_data()
