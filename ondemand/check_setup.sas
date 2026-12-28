/*
Purpose: Check a fresh clone or pull in SAS OnDemand before running anything:
         the repo is where the programs expect it, PROJECT_ROOT is set, and
         the code, config and results folders are all there.
Inputs:  The repo in REPO_DIR (put there by get_repo.sas). Change REPO_DIR
         below if it is elsewhere.
Outputs: One "NOTE: [check_setup] OK <path>" line per path, or an ERROR line
         naming what is missing. Ends with NOTE: [check_setup] DONE when all
         paths are found. Writes no files.
Usage:   Open this file in SAS Studio and submit it after every get_repo.sas.
         Steps: docs/setup-sas-ondemand.md, "After Every Clone or Pull".
*/
%let REPO_DIR = %sysget(HOME)/sas-analytics-project;
/* The pipeline and the tests find the repo through PROJECT_ROOT. */
options set=PROJECT_ROOT="&REPO_DIR.";

%macro check_setup();
  %local paths i path missing;
  %let paths = config/datasets.csv config/source_files.csv config/column_map.csv
               config/value_map.csv src/pipeline/pipeline_config.sas
               src/pipeline/run_pipeline.sas src/pipeline/fetch_kaggle_data.sas
               src/macros tests/test_fetch_macros.sas results/logs;
  %let missing = 0;
  %do i = 1 %to %sysfunc(countw(&paths., %str( )));
    %let path = %scan(&paths., &i., %str( ));
    %if %sysfunc(fileexist(&REPO_DIR./&path.)) %then
      %put NOTE: [check_setup] OK &path.;
    %else %do;
      %put %str(E)RROR: [check_setup] Missing &REPO_DIR./&path.. Submit get_repo.sas again, or fix REPO_DIR.;
      %let missing = %eval(&missing. + 1);
    %end;
  %end;
  %if &missing. = 0 %then
    %put NOTE: [check_setup] DONE. PROJECT_ROOT=%sysget(PROJECT_ROOT). Ready to run.;
  %else
    %put %str(E)RROR: [check_setup] &missing. path(s) missing. Nothing will run until they are there.;
%mend check_setup;

%check_setup()
