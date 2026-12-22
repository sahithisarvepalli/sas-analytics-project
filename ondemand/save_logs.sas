/*
Purpose: Run SAS programs from this repo in SAS OnDemand and save each log
         under results/logs/ at the same path as its program, for the CI
         log check (ci/check_sas_logs.py).
Inputs:  The repo in your SAS OnDemand home folder as
         sas-analytics-project (put there by get_repo.sas). Change REPO_DIR
         below if it is elsewhere.
Outputs: results/logs/<path of program>.log for each program that was run,
         for example results/logs/src/pipeline/run_pipeline.log, and one NOTE
         per program in the LOG tab with its ERROR and WARNING counts.
Usage:   Open this file in SAS Studio and submit it. As written it runs the
         SAS tests and then the pipeline. To run fewer, delete lines at the
         bottom. Then submit zip_results.sas, download the zip and unzip it at
         the top of your clone (steps: docs/setup-sas-ondemand.md).
*/
%let REPO_DIR = %sysget(HOME)/sas-analytics-project;
/* pipeline_config.sas and the tests find the repo through PROJECT_ROOT. */
options set=PROJECT_ROOT="&REPO_DIR.";

/* Create each missing folder of a path relative to REPO_DIR, like mkdir -p. */
%macro save_logs_mkdirs(path);
  %local i seg parent rc;
  %let parent = &REPO_DIR.;
  %do i = 1 %to %sysfunc(countw(&path., /));
    %let seg = %scan(&path., &i., /);
    %if not %sysfunc(fileexist(&parent./&seg.)) %then
      %let rc = %sysfunc(dcreate(&seg., &parent.));
    %let parent = &parent./&seg.;
  %end;
%mend save_logs_mkdirs;

/* Run one program, path relative to the repo and without .sas. */
%macro save_log(program);
  %local name folder;
  %let name = %scan(&program., -1, /);
  %if %length(&name.) < %length(&program.) %then
    %let folder = %substr(&program., 1, %eval(%length(&program.) - %length(&name.) - 1));
  %save_logs_mkdirs(results/logs/&folder.)
  proc printto log="&REPO_DIR./results/logs/&program..log" new; run;
  %include "&REPO_DIR./&program..sas";
  proc printto; run;
  /* The LOG tab shows nothing while a program runs, so say how it went. */
  data _null_;
    infile "&REPO_DIR./results/logs/&program..log" truncover end=last;
    input line $char8.;
    errors + (line =: 'ERROR');
    warnings + (line =: 'WARNING');
    if last then put "NOTE: [save_logs] &program.: " errors 'ERROR and ' warnings 'WARNING line(s).';
  run;
%mend save_log;

/* test_fetch_macros has 1 ERROR line on purpose (EXPECT-LOG in the file). */
%save_log(tests/test_fetch_macros)
%save_log(src/pipeline/run_pipeline)
