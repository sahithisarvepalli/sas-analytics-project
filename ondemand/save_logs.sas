/*
Purpose: Run SAS programs from this repo in SAS OnDemand and save each log
         under results/logs/ at the same path as its program, for the CI
         log check (ci/check_sas_logs.py).
Inputs:  REPO_DIR (folder with the uploaded code) and RUN_COMMIT (its commit),
         both set by run_on_sas.py.
Outputs: results/logs/<path of program>.log for each program that was run,
         for example results/logs/src/pipeline/run_pipeline.log, and one NOTE
         per program in the session log with its ERROR and WARNING counts.
Usage:   "make sas-run" on your computer uploads the code, submits this file
         and brings the logs back (docs/setup-sas-ondemand.md).
*/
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

/* Start the log with what ran: the commit, the SAS release and the SHA-256 of
   each source file. CI compares the hashes with the files in the repo.
   REMEMBER: a commit ID alone does not prove what ran, because a file edited
   in SAS Studio keeps the same commit. A hash of the file does. */
%macro save_logs_run_info(program);
  %put NOTE: [save_log] START &program. commit=&RUN_COMMIT. sas=&sysvlong.;
  data _null_;
    length folder $ 40 path $ 400 sha256 $ 64;
    path = "&program..sas";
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
  %include "&REPO_DIR./&program..sas";
  /* CI fails without this line: the log was cut off. */
  %put NOTE: [save_log] END &program.;
  proc printto; run;
  /* The program wrote to its own log, so say here how it went. */
  data _null_;
    infile "&REPO_DIR./results/logs/&program..log" truncover end=last;
    input line $char8.;
    errors + (line =: 'ERROR');
    warnings + (line =: 'WARNING');
    if last then put "NOTE: [save_logs] &program.: " errors 'ERROR and ' warnings 'WARNING line(s).';
  run;
%mend save_log;

/* CI requires a log for each tests/test_*.sas and for run_pipeline.
   test_fetch_macros has 1 ERROR line on purpose (EXPECT-LOG in the file). */
%save_log(tests/test_fetch_macros)
%save_log(src/pipeline/run_pipeline)
