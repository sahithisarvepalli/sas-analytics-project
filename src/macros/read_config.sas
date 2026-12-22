/*
Purpose: Read the two config files, so a new client is new rows, not new code.
Inputs:  config/datasets.csv: one row per Kaggle dataset.
         config/column_map.csv: source_column feeds target_column. Rows for
         client * list every target column and its default.
Outputs: WORK.DATASETS and WORK.COLUMN_MAP. Globals N_CLIENTS and, for client
         number 1, 2 and so on, one per column of datasets.csv: CLIENT_ID1,
         SOURCE_FILE1 ...
Usage:   %read_config()
         %do i = 1 %to &N_CLIENTS.; %put &&client_id&i.; %end;
*/
%macro read_config();
  %global N_CLIENTS;
  %let N_CLIENTS = 0;
  data work.datasets;
    infile "&PROJECT_ROOT./config/datasets.csv" dsd firstobs=2 truncover;
    length client_id $ 32 client_name $ 80 kaggle_owner kaggle_dataset $ 100
           dataset_version $ 10 source_file $ 100 expected_rows $ 12
           expected_paid_total $ 20 sha256 $ 64
           region_detail $ 8 required_columns $ 500;
    input client_id client_name kaggle_owner kaggle_dataset dataset_version
          source_file expected_rows expected_paid_total sha256
          region_detail required_columns;
    required_columns = compress(required_columns, '0D'x);
    if client_id ne ' ';
  run;

  /* REMEMBER: &&client_id&i. resolves in two passes: first to &client_id1, then
     to its value. */
  data _null_;
    set work.datasets;
    array setting{*} _character_;
    do i = 1 to dim(setting);
      call symputx(cats(vname(setting{i}), _n_), setting{i}, 'G');
    end;
    call symputx('N_CLIENTS', _n_, 'G');
  run;

  data work.column_map;
    infile "&PROJECT_ROOT./config/column_map.csv" dsd firstobs=2 truncover;
    length client_id $ 32 source_column $ 100 target_column $ 32 default_value $ 100;
    input client_id source_column target_column default_value;
    default_value = compress(default_value, '0D'x);
    if client_id ne ' ';
  run;
%mend read_config;
