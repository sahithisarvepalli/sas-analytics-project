/*
Purpose: Write the results that are committed to the repo.
Inputs:  data/processed/kpi/ from build_kpi_tables.sas and
         score_high_cost_members.sas; region_detail in config/datasets.csv.
Outputs: results/data/<client_id>/<table>.csv, and one OUTPUT line per file
         with its rows and SHA-256, which CI compares with the file. Groups
         of fewer than 11 members are left out; a table with nothing else in it
         is not written. A column that holds only a default value, because the
         client's files lack it, is left out, and so is a table about one.
Usage:   Runs after score_high_cost_members.sas in run_pipeline.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro export_results();
  %local i j tables table file by_kpis by_monthly by_paid_to_billed by_network_summary
         by_diagnosis_summary by_dash_headline by_dash_monthly by_dash_region_network
         by_dash_paid_to_billed_region by_model_evaluation by_provider_summary
         by_setting_summary by_condition_summary order_kpis order_monthly
         order_paid_to_billed order_network_summary order_diagnosis_summary
         order_provider_summary order_setting_summary order_condition_summary
         order_dash_headline order_dash_monthly order_dash_region_network
         order_dash_paid_to_billed_region order_model_evaluation subject_kpis
         subject_monthly subject_paid_to_billed subject_network_summary
         subject_diagnosis_summary subject_provider_summary subject_setting_summary
         subject_condition_summary subject_dash_headline subject_dash_monthly
         subject_dash_region_network subject_dash_paid_to_billed_region
         subject_model_evaluation;
  /* What each table is grouped by, outermost first. The others have one row. */
  %let by_kpis = member_region in_network age_band;
  %let by_monthly = month member_region in_network;
  %let by_paid_to_billed = member_region in_network;
  %let by_network_summary = in_network;
  %let by_diagnosis_summary = diagnosis_code;
  %let by_provider_summary = provider_id;
  %let by_setting_summary = place_of_service;
  %let by_condition_summary = condition;
  %let by_dash_monthly = month;
  %let by_dash_region_network = member_region in_network;
  %let by_dash_paid_to_billed_region = member_region;
  /* How each file is sorted, when that is not by the columns above. The keys are
     named here so the files do not depend on the order of the saved tables. */
  %let order_kpis = age_band member_region in_network;
  %let order_diagnosis_summary = descending paid_total diagnosis_code;
  %let order_provider_summary = descending paid_total provider_id;
  %let order_setting_summary = descending paid_total place_of_service;
  %let order_condition_summary = descending member_avg condition;
  %let order_dash_paid_to_billed_region = descending paid_total member_region;
  /* What a table is about. Without it in the client's files there is nothing to
     publish, so the table is not written. */
  %let subject_monthly = month;
  %let subject_dash_monthly = month;
  %let subject_paid_to_billed = paid_to_billed_pct;
  %let subject_dash_paid_to_billed_region = paid_to_billed_pct;
  %let subject_network_summary = in_network;
  %let subject_diagnosis_summary = diagnosis_code;
  %let subject_provider_summary = provider_id;
  %let subject_setting_summary = place_of_service;

  %read_config()
  %do i = 1 %to &N_CLIENTS.;
    %let tables = network_summary diagnosis_summary provider_summary setting_summary
                  condition_summary dash_headline dash_monthly
                  dash_region_network dash_paid_to_billed_region model_evaluation;
    /* A region with one claim would show that claim's amount, so the full
       region tables are written only where config/datasets.csv says all. */
    %if "&&region_detail&i." = "all" %then %let tables = kpis monthly paid_to_billed &tables.;
    %else %put NOTE: [export_results] &&client_id&i.: kpis monthly and paid_to_billed stay in SAS OnDemand.;

    %make_folders(root=&PROJECT_ROOT., path=results/data/&&client_id&i.)
    %do j = 1 %to %sysfunc(countw(&tables.));
      %let table = %scan(&tables., &j.);
      %let file = results/data/&&client_id&i../&table..csv;
      %hide_small_groups(data=kpi.&table., client=&&client_id&i., by=&&by_&table.,
        order_by=&&order_&table., out=work.export_rows)
      %if &HIDDEN_ROWS. > 0 %then
        %put NOTE: [export_results] &file. leaves out &HIDDEN_ROWS. row(s) to protect small groups.;
      /* A default such as Z00 or in network is not data, so it is never published. */
      %find_default_columns(data=work.export_rows, client=&&client_id&i.)
      %if %length(&DEFAULT_COLUMNS.) > 0 and %length(&&subject_&table.) > 0 %then %do;
        %if %sysfunc(findw(&DEFAULT_COLUMNS., &&subject_&table.)) > 0 %then %do;
          %put NOTE: [export_results] &file. is not written: the source has no &&subject_&table..;
          %let VISIBLE_ROWS = 0;
        %end;
      %end;
      %if &VISIBLE_ROWS. > 0 and %length(&DEFAULT_COLUMNS.) > 0 %then %do;
        data work.export_rows;
          set work.export_rows(drop=&DEFAULT_COLUMNS.);
        run;
      %end;
      %if &VISIBLE_ROWS. > 0 %then %do;
        %write_csv(data=work.export_rows, client=&&client_id&i., path=&PROJECT_ROOT./&file.)
        /* Read the file back for its rows and SHA-256. */
        %check_csv_file(path=&PROJECT_ROOT./&file., columns=claims)
        %if %length(&CSV_PROBLEM.) > 0 %then %do;
          %pipeline_fail(source=export_results, message=&file.: &CSV_PROBLEM..)
          %return;
        %end;
        %put NOTE: [export_results] OUTPUT &file. rows=&CSV_ROWS. sha256=&CSV_SHA256.;
      %end;
    %end;
  %end;
%mend export_results;

%export_results()
