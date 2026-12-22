/*
Purpose: Read a client's CSV into the common columns, as text. Columns are
         found by name, so their order in the file does not matter.
Inputs:  client= client_id in WORK.COLUMN_MAP (see read_config.sas);
         path= the CSV; out= dataset to write.
Outputs: out= with CLIENT_ID, SOURCE_ROW, ROW_SHA256 (the hash of the whole
         line, to find repeated rows) and one text column RAW_<target> per
         target column. Global MAP_PROBLEM: every column that is missing or
         that the map does not mention, or blank when all is well.
Usage:   %read_mapped_csv(client=client_a, path=/path/insurance.csv, out=work.source)
         stage_client.sas turns the text into numbers and dates.
*/
%macro read_mapped_csv(client=, path=, out=);
  %global MAP_PROBLEM;
  %local n_columns n_targets n_unknown missing extra t;
  %let MAP_PROBLEM =;
  %let extra =;
  %let n_columns = 0;
  %let n_targets = 0;

  /* REMEMBER: INPUT @ loads the line into _INFILE_ and waits. Change _INFILE_
     and the next INPUT reads the changed text. */
  data work._map_header(keep=source_column position);
    infile "&path." dsd lrecl=32767 truncover obs=1;
    length source_column $ 100;
    input @;
    _infile_ = compress(_infile_, '0D'x);
    if _infile_ =: 'EFBBBF'x then _infile_ = substr(_infile_, 4);
    n_columns = countw(_infile_, ',', 'mq');
    call symputx('n_columns', n_columns, 'L');
    do position = 1 to n_columns;
      input source_column @;
      output;
    end;
  run;

  proc sql noprint;
    create table work._map_columns as
      select base.target_column, own.source_column, header.position,
             coalescec(own.default_value, base.default_value) as default_value
      from work.column_map(where=(client_id = '*')) as base
        left join work.column_map(where=(client_id = "&client.")) as own
          on base.target_column = own.target_column
        left join work._map_header as header
          on own.source_column = header.source_column
      order by base.target_column;
    select count(*) into :n_unknown trimmed
      from work.column_map
      where client_id = "&client."
        and target_column not in
          (select target_column from work.column_map where client_id = '*')
        and target_column ne '_IGNORE_';
    /* A new column may mean that the file changed or holds personal data, so
       someone should look first. The odd characters could break the message. */
    select coalescec(prxchange('s/[^\w .-]/_/', -1, strip(source_column)), 'a column without a name')
      into :extra separated by ' and '
      from work._map_header
      where source_column not in
        (select source_column from work.column_map where client_id = "&client.");
  quit;

  data _null_;
    set work._map_columns end=last;
    length missing $ 500;
    retain missing ' ';
    if source_column ne ' ' and position = . then missing = catx(' and ', missing, source_column);
    call symputx(cats('target', _n_), target_column, 'L');
    call symputx(cats('position', _n_), coalesce(position, 0), 'L');
    call symputx(cats('default', _n_), default_value, 'L');
    if last then do;
      call symputx('n_targets', _n_, 'L');
      call symputx('missing', missing, 'L');
    end;
  run;

  %if &n_unknown. > 0 %then
    %let MAP_PROBLEM = config/column_map.csv maps to a column that has no * row;
  %else %do;
    %if %length(&missing.) > 0 %then %let MAP_PROBLEM = missing column(s): &missing.;
    %if %length(&missing.) > 0 and %length(&extra.) > 0 %then %let MAP_PROBLEM = &MAP_PROBLEM. -;
    %if %length(&extra.) > 0 %then
      %let MAP_PROBLEM = &MAP_PROBLEM. not in config/column_map.csv: &extra.;
  %end;
  %if %length(&MAP_PROBLEM.) = 0 %then %do;
    data &out.(drop=_column);
      length client_id $ 32 source_row 8 row_sha256 $ 64
        %do t = 1 %to &n_targets.;
          raw_&&target&t.
        %end;
        $ 200;
      array _value{&n_columns.} $ 200 _temporary_;
      infile "&path." dsd lrecl=32767 truncover firstobs=2;
      input @;
      _infile_ = compress(_infile_, '0D'x);
      if _infile_ = ' ' then delete;
      row_sha256 = hashing('sha256', _infile_);
      do _column = 1 to &n_columns.;
        input _value{_column} : $200. @;
      end;
      client_id = "&client.";
      source_row + 1;
      %do t = 1 %to &n_targets.;
        %if &&position&t. > 0 %then %do;
          raw_&&target&t. = _value{&&position&t.};
        %end;
        %else %if "&&default&t." = "_ROW_" %then %do;
          raw_&&target&t. = cats(source_row);
        %end;
        %else %do;
          raw_&&target&t. = "&&default&t.";
        %end;
      %end;
    run;
  %end;

  proc datasets library=work nolist nowarn;
    delete _map_header _map_columns;
  quit;
%mend read_mapped_csv;
