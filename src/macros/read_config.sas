/*
Purpose: Read the config files, so a new client is new rows, not new code.
Inputs:  config/datasets.csv: one row per client and its Kaggle dataset.
         config/source_files.csv: one row per file. FILE_ROLE is claims or
         members.
         config/column_map.csv: source_column feeds target_column. Rows for
         client * list every target column, its default, and the file it comes
         from when a client has a members file.
         config/value_map.csv: the label for each code in a column.
         Target _CONDITION_ is a yes or no column for a chronic condition. Its
         name is in DEFAULT_VALUE, and its codes map to Yes and No.
Outputs: WORK.DATASETS, SOURCE_FILES, COLUMN_MAP and VALUE_MAP. Globals
         N_CLIENTS and, for client number 1, 2 and so on, one per column of
         datasets.csv: CLIENT_ID1, REGION_DETAIL1 ... In the same way N_FILES,
         FILE_CLIENT1, FILE_ROLE1, SOURCE_FILE1 ... for the files.
Usage:   %read_config()
         %do i = 1 %to &N_CLIENTS.; %put &&client_id&i.; %end;
*/
%macro read_config();
  %global N_CLIENTS N_FILES;
  %let N_CLIENTS = 0;
  %let N_FILES = 0;
  data work.datasets;
    infile "&PROJECT_ROOT./config/datasets.csv" dsd firstobs=2 truncover;
    length client_id $ 32 client_name $ 80 kaggle_owner kaggle_dataset $ 100
           dataset_version $ 10 expected_paid_total $ 20 region_detail $ 8
           data_as_of $ 10 missing_text $ 10 amount_name $ 40 data_note $ 400;
    input client_id client_name kaggle_owner kaggle_dataset dataset_version
          expected_paid_total region_detail data_as_of missing_text amount_name data_note;
    data_note = compress(data_note, '0D'x);
    if client_id ne ' ';
  run;

  data work.source_files;
    infile "&PROJECT_ROOT./config/source_files.csv" dsd firstobs=2 truncover;
    length file_client $ 32 file_role $ 8 source_file $ 100 place_of_service $ 20
           expected_rows $ 12 sha256 $ 64;
    input file_client file_role source_file place_of_service expected_rows sha256;
    sha256 = compress(sha256, '0D'x);
    if file_client ne ' ';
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
  data _null_;
    set work.source_files;
    array setting{*} _character_;
    do i = 1 to dim(setting);
      call symputx(cats(vname(setting{i}), _n_), setting{i}, 'G');
    end;
    call symputx('N_FILES', _n_, 'G');
  run;

  data work.column_map;
    infile "&PROJECT_ROOT./config/column_map.csv" dsd firstobs=2 truncover;
    length client_id $ 32 file_role $ 8 source_column $ 100 target_column $ 32
           default_value $ 100;
    input client_id file_role source_column target_column default_value;
    default_value = compress(default_value, '0D'x);
    if client_id ne ' ';
  run;

  data work.value_map;
    infile "&PROJECT_ROOT./config/value_map.csv" dsd firstobs=2 truncover;
    length client_id $ 32 target_column $ 32 source_value value_label $ 80;
    input client_id target_column source_value value_label;
    value_label = compress(value_label, '0D'x);
    if client_id ne ' ';
  run;
%mend read_config;
