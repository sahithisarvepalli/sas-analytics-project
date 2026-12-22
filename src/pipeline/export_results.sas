/*
Purpose: Write the results that are committed to the repo.
Inputs:  data/processed/kpi/ from build_kpi_tables.sas and
         score_high_cost_members.sas; region_detail in config/datasets.csv.
Outputs: results/data/<client_id>/<table>.csv, and one OUTPUT line per file
         with its rows and SHA-256, which CI compares with the file.
Usage:   Runs after score_high_cost_members.sas in run_pipeline.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";

%macro export_results();
  %local i j n tables table file;
  %let n = 0;
  data _null_;
    set work.datasets end=last;
    call symputx(cats('client', _n_), client_id, 'L');
    call symputx(cats('detail', _n_), region_detail, 'L');
    if last then call symputx('n', _n_, 'L');
  run;

  %do i = 1 %to &n.;
    %let tables = network_summary diagnosis_summary dash_headline dash_monthly
                  dash_region_network dash_loss_ratio_region model_evaluation;
    /* A region with one claim would show that claim's amount, so the full
       region tables are written only where config/datasets.csv says all. */
    %if "&&detail&i." = "all" %then %let tables = kpis monthly loss_ratio &tables.;
    %else %put NOTE: [export_results] &&client&i.: kpis monthly and loss_ratio stay in SAS OnDemand.;

    %make_folders(root=&PROJECT_ROOT., path=results/data/&&client&i.)
    %do j = 1 %to %sysfunc(countw(&tables.));
      %let table = %scan(&tables., &j.);
      %let file = results/data/&&client&i../&table..csv;
      %write_csv(data=kpi.&table., client=&&client&i., path=&PROJECT_ROOT./&file.)
      /* Read the file back for its rows and SHA-256. */
      %check_csv_file(path=&PROJECT_ROOT./&file., columns=claims)
      %if %length(&CSV_PROBLEM.) > 0 %then %do;
        %pipeline_fail(source=export_results, message=&file.: &CSV_PROBLEM..)
        %return;
      %end;
      %put NOTE: [export_results] OUTPUT &file. rows=&CSV_ROWS. sha256=&CSV_SHA256.;
    %end;
  %end;
%mend export_results;

%export_results()
