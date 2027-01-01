/*
Purpose: Run the pipeline end to end. The run order lives here, so program
         names say what each step does instead of carrying a number.
Inputs:  The files in config/, and the Kaggle datasets they name.
Outputs: data/raw/<client>/ and data/processed/ (git-ignored), and
         results/data/<client>/. Ends with NOTE: [run_pipeline] DONE or an
         ERROR line; after a failed step the later steps are skipped.
Usage:   Submit ondemand/save_logs.sas, which runs this file and saves its log.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

/* REMEMBER: a macro cannot be defined again while it runs. Each program below
   includes pipeline_config.sas, so RUN_STEP must stay out of src/macros/. */
%macro run_step(program);
  %if &PIPELINE_STATUS. = OK %then %do;
    %put NOTE: [run_pipeline] Starting &program..;
    %let syscc = 0;
    %include "&PROJECT_ROOT./src/pipeline/&program..sas";
    /* Ends a statement the program left open, or it would swallow the check. */
    ;
    /* A step that already failed has said why; one message is enough. */
    %if &PIPELINE_STATUS. = OK %then %fail_on_sas_error(source=&program.);
  %end;
  %else %put NOTE: [run_pipeline] Skipped &program.: an earlier step failed.;
%mend run_step;

/* 1. Download the source files that are not in data/raw/ yet. */
%run_step(fetch_kaggle_data)
/* 2. Read each file into the common columns, build the shared tables, and turn
      them into the star schema. */
%run_step(ingest_source_files)
%run_step(load_staging)
%run_step(load_star_schema)
/* 3. Summarize the star schema and test the high-cost model, then write the
      files that are committed. */
%run_step(build_kpi_tables)
%run_step(score_high_cost_members)
%run_step(export_results)

%macro finish_pipeline();
  %if &PIPELINE_STATUS. = OK %then
    %put NOTE: [run_pipeline] DONE. All steps passed for RUN_DATE=&RUN_DATE..;
  %else
    %put %str(E)RROR: [run_pipeline] FAILED. Fix the first message above and run again.;
%mend finish_pipeline;
%finish_pipeline()
