/*
Purpose: Name the columns of a result table that hold only a default value,
         because the client's files have no column to fill them from, such as
         Z00 for diagnosis_code or 0 for billed_amount.
Inputs:  data= the table, as library.table; client= client_id. WORK.COLUMN_MAP
         and WORK.SOURCE_FILES from read_config.sas.
Outputs: Global DEFAULT_COLUMNS: those columns in lowercase, space separated,
         or blank.
Usage:   %find_default_columns(data=work.export_rows, client=client_a)
*/
/* REMEMBER: MADE_FROM in ci/check_repo_guardrails.py lists the same pairs, and
   CI fails a committed result file that still has one of these columns. */
%macro find_default_columns(data=, client=);
  %global DEFAULT_COLUMNS;
  %let DEFAULT_COLUMNS =;
  proc sql noprint;
    create table work._made_from (result_column char(32), common_column char(32));
    insert into work._made_from
      values ('month', 'service_date')
      values ('in_network', 'in_network')
      values ('utilization_pct', 'in_network')
      values ('diagnosis_code', 'diagnosis_code')
      values ('provider_id', 'provider_id')
      values ('place_of_service', 'place_of_service')
      values ('billed_total', 'billed_amount')
      values ('paid_to_billed_pct', 'billed_amount')
      values ('allowed_total', 'allowed_amount')
      values ('allowed_ratio_pct', 'allowed_amount');
    /* Files split by setting give the place of service without a column. */
    create table work._supplied as
      select lowcase(target_column) as common_column length=32
        from work.column_map
        where client_id = "&client." and source_column ne ' '
      union
      select 'place_of_service' as common_column length=32
        from work.source_files
        where file_client = "&client." and place_of_service ne ' ';
    select m.result_column into :DEFAULT_COLUMNS separated by ' '
      from dictionary.columns as c
        inner join work._made_from as m on lowcase(c.name) = m.result_column
      where c.libname = "%upcase(%scan(&data., 1, .))"
        and c.memname = "%upcase(%scan(&data., 2, .))"
        and m.common_column not in (select common_column from work._supplied);
    drop table work._made_from, work._supplied;
  quit;
%mend find_default_columns;
