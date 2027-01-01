/*
Purpose: The one settings file. Sets PROJECT_ROOT, the run date, folders and
         options, and loads the shared macros and functions.
Inputs:  PROJECT_ROOT environment variable (set by ondemand/save_logs.sas and
         ondemand/check_setup.sas).
Outputs: Global macro variables PROJECT_ROOT, RUN_DATE, FORCE_DOWNLOAD,
         PIPELINE_DEBUG, KAGGLE_LOGIN_FILE, RAW_DIR and PIPELINE_STATUS.
         Libraries STAGING, DW and KPI.
Usage:   Every pipeline program includes this file first. To change a setting
         for one session, submit it before the pipeline, for example:
           %let RUN_DATE = 2026-12-08;
           %let FORCE_DOWNLOAD = 1;
*/
/* REMEMBER: define a macro that is called with () as %macro name();. After
   %macro name; the call %name() leaves the () behind as SAS code. That is an
   error, and it swallows the next statement up to its semicolon. */
%macro set_project_root();
  %global PROJECT_ROOT;
  %let PROJECT_ROOT =;
  /* SYSEXIST first: %SYSGET on an unset variable writes a WARNING. */
  %if %sysfunc(sysexist(PROJECT_ROOT)) %then %let PROJECT_ROOT = %sysget(PROJECT_ROOT);
  %if %length(&PROJECT_ROOT.) = 0 %then %do;
    %put %str(E)RROR: [pipeline_config] PROJECT_ROOT is not set. Submit ondemand/check_setup.sas first.;
    %abort cancel;
  %end;
%mend set_project_root;
%set_project_root()

/* Give a setting its default only when the session has not set it already. */
%macro default_setting(name, value);
  %if not %symexist(&name.) %then %global &name.;
  %if %length(&&&name.) = 0 %then %let &name. = &value.;
%mend default_setting;
%default_setting(RUN_DATE, %sysfunc(today(), yymmdd10.))
%default_setting(FORCE_DOWNLOAD, 0)
%default_setting(PIPELINE_DEBUG, 0)
%default_setting(KAGGLE_LOGIN_FILE, %sysget(HOME)/kaggle.json)

%global RAW_DIR PIPELINE_STATUS;
%let RAW_DIR = &PROJECT_ROOT./data/raw;
/* OK until a step calls %pipeline_fail; run_pipeline.sas skips later steps. */
%let PIPELINE_STATUS = OK;

/* REMEMBER: a macro found through SASAUTOS is compiled once per session and
   is not read again when its file changes. After a pull in the same SAS
   Studio session the old version would run, so include the files instead. */
%include "&PROJECT_ROOT./src/macros/pipeline_fail.sas";
%include "&PROJECT_ROOT./src/macros/fail_on_sas_error.sas";
%include "&PROJECT_ROOT./src/macros/make_folders.sas";
%include "&PROJECT_ROOT./src/macros/assign_libraries.sas";
%include "&PROJECT_ROOT./src/macros/define_functions.sas";
%include "&PROJECT_ROOT./src/macros/read_kaggle_login.sas";
%include "&PROJECT_ROOT./src/macros/download_file.sas";
%include "&PROJECT_ROOT./src/macros/extract_from_zip.sas";
%include "&PROJECT_ROOT./src/macros/check_csv_file.sas";
%include "&PROJECT_ROOT./src/macros/make_numbered_vars.sas";
%include "&PROJECT_ROOT./src/macros/read_config.sas";
%include "&PROJECT_ROOT./src/macros/read_mapped_csv.sas";
%include "&PROJECT_ROOT./src/macros/join_member_file.sas";
%include "&PROJECT_ROOT./src/macros/apply_value_map.sas";
%include "&PROJECT_ROOT./src/macros/stage_client.sas";
%include "&PROJECT_ROOT./src/macros/stage_conditions.sas";
%include "&PROJECT_ROOT./src/macros/make_age_band_format.sas";
%include "&PROJECT_ROOT./src/macros/summarize_claims.sas";
%include "&PROJECT_ROOT./src/macros/summarize_conditions.sas";
%include "&PROJECT_ROOT./src/macros/hide_small_groups.sas";
%include "&PROJECT_ROOT./src/macros/write_csv.sas";
%include "&PROJECT_ROOT./src/macros/find_default_columns.sas";
%include "&PROJECT_ROOT./src/macros/build_star_schema.sas";
%include "&PROJECT_ROOT./src/macros/check_star_schema.sas";
%include "&PROJECT_ROOT./src/macros/replace_tables.sas";
%include "&PROJECT_ROOT./src/macros/replace_star_schema.sas";
%include "&PROJECT_ROOT./src/macros/quantile_linear.sas";
%include "&PROJECT_ROOT./src/macros/evaluate_predictions.sas";
%include "&PROJECT_ROOT./src/macros/add_condition_flags.sas";
%include "&PROJECT_ROOT./src/macros/fit_high_cost_model.sas";
%include "&PROJECT_ROOT./src/macros/expect.sas";

%macro set_pipeline_options();
  %if &PIPELINE_DEBUG. = 1 %then %do;
    options mprint mlogic symbolgen;
  %end;
  %else %do;
    options nomprint nomlogic nosymbolgen;
  %end;
  /* REMEMBER: a MERGE without BY pairs rows by position and says nothing. With
     this option it is an ERROR. */
  options mergenoby=error;
  /* YYYY-MM-DD only: a bad date must stop the run, not turn into today. */
  %if not %sysfunc(prxmatch(/^\d{4}-\d{2}-\d{2}$/, &RUN_DATE.)) %then
    %pipeline_fail(source=pipeline_config, message=RUN_DATE must be YYYY-MM-DD.);
  %else %if %sysfunc(inputn(&RUN_DATE., yymmdd10.)) = . %then
    %pipeline_fail(source=pipeline_config, message=RUN_DATE is not a real date.);
%mend set_pipeline_options;
%set_pipeline_options()
%assign_libraries(root=&PROJECT_ROOT.)
%define_functions()

%put NOTE: [pipeline_config] PROJECT_ROOT=&PROJECT_ROOT. RUN_DATE=&RUN_DATE. status=&PIPELINE_STATUS.;
