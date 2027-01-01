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
Usage:   "make sas-run" on your computer runs this file for you. To run it by
         hand, open it in SAS Studio and submit it. As written it runs the
         SAS tests and then the pipeline. To run fewer, delete lines at the
         bottom. Then submit zip_results.sas, download the zip and unzip it at
         the top of your clone (steps: docs/setup-sas-ondemand.md).
*/
/* run_on_sas.py sets REPO_DIR and RUN_COMMIT before it includes this file. */
%if not %symexist(REPO_DIR) %then %do;
  %let REPO_DIR = %sysget(HOME)/sas-analytics-project;
%end;
/* pipeline_config.sas and the tests find the repo through PROJECT_ROOT. */
options set=PROJECT_ROOT="&REPO_DIR.";
/* REMEMBER: NONOTES also hides lines our own code writes with PUT or %PUT if
   they start with NOTE:. A SASPy session may start with it on. */
options notes source;
/* SAS OnDemand turns FULLSTIMER on: about 15 lines of statistics per step, which
   hide the messages that matter. The run time of each step is still shown. */
options nofullstimer;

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

/* Start the log with what ran: the commit, the SAS release and the SHA-256 of
   each source file. CI compares the hashes with the files in the repo.
   REMEMBER: a commit ID alone does not prove what ran, because a file edited
   in SAS Studio keeps the same commit. A hash of the file does. */
%macro save_logs_run_info(program);
  data _null_;
    length file line $ 400 commit $ 40;
    commit = 'unknown';
    if symexist('RUN_COMMIT') then commit = symget('RUN_COMMIT');
    file = "&REPO_DIR./.git/HEAD";
    if commit = 'unknown' and fileexist(file) then do;
      /* FILEVAR= opens the file named in FILE, and the next one when it changes. */
      infile git filevar=file truncover;
      input line $400.;
      if line =: 'ref: ' then do;
        file = cats("&REPO_DIR./.git/", substr(line, 6));
        if fileexist(file) then input line $400.;
      end;
      if prxmatch('/^[0-9a-f]{40}\s*$/', line) then commit = line;
    end;
    put "NOTE: [save_log] START &program. commit=" commit "sas=&sysvlong.";
    stop;
  run;
  data _null_;
    length folder $ 40 path $ 400 sha256 $ 64;
    path = "&program..sas";
    link print_hash;
    path = 'ondemand/save_logs.sas';
    link print_hash;
    do folder = 'src/pipeline', 'src/macros', 'config';
      rc = filename('_src', cats("&REPO_DIR./", folder));
      did = dopen('_src');
      if did > 0 then do;
        do i = 1 to dnum(did);
          path = catx('/', folder, dread(did, i));
          if scan(path, -1, '.') in ('sas', 'csv') and path ne "&program..sas" then link print_hash;
        end;
        rc = dclose(did);
      end;
      rc = filename('_src');
    end;
    stop;
    print_hash:
      sha256 = lowcase(hashing_file('sha256', cats("&REPO_DIR./", path)));
      put 'NOTE: [save_log] SOURCE ' path 'sha256=' sha256;
    return;
  run;
%mend save_logs_run_info;

/* Run one program, path relative to the repo and without .sas. */
%macro save_log(program);
  %local name folder;
  %let name = %scan(&program., -1, /);
  %if %length(&name.) < %length(&program.) %then
    %let folder = %substr(&program., 1, %eval(%length(&program.) - %length(&name.) - 1));
  %save_logs_mkdirs(results/logs/&folder.)
  /* 256 is the widest log line, so long messages are not split over lines. */
  options linesize=256;
  proc printto log="&REPO_DIR./results/logs/&program..log" new; run;
  %save_logs_run_info(&program.)
  /* Each program starts clean. SYSCC keeps the worst code of the session, and
     check_star_schema.sas fails on it, so one program's error would otherwise
     fail the checks of the next. Its ERROR lines stay in its own log. */
  %let syscc = 0;
  %include "&REPO_DIR./&program..sas";
  /* Ends a statement the program left open, or it would swallow PRINTTO. */
  ;
  /* CI fails without this line: the log was cut off. */
  %put NOTE: [save_log] END &program.;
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

/* CI requires a log for each tests/test_*.sas and for run_pipeline. */
%save_log(tests/test_fetch_macros)
%save_log(tests/test_staging)
%save_log(tests/test_kpi_tables)
%save_log(tests/test_star_schema)
%save_log(tests/test_high_cost_model)
%save_log(src/pipeline/run_pipeline)
