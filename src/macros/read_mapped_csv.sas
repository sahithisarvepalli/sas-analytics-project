/*
Purpose: Read a client's CSV into the common columns, as text. Columns are
         found by name, so their order in the file does not matter.
Inputs:  client= client_id in WORK.COLUMN_MAP (see read_config.sas);
         role= claims or members, the kind of file; path= the CSV; out= dataset
         to write; missing_text= text that means no value, such as NA; place=
         place of service of every claim in the file. The last two can be blank.
Outputs: out= with CLIENT_ID, SOURCE_ROW, ROW_SHA256 (the hash of the whole
         line, to find repeated rows) and one text column RAW_<target> per
         target column, or per member column for role=members. Global
         MAP_PROBLEM: every column that is missing or that the map does not
         mention, or blank when all is well. Each _CONDITION_ column of the map
         becomes RAW_CONDITION1, 2 and so on.
Usage:   %read_mapped_csv(client=client_a, path=/path/insurance.csv, out=work.source)
         stage_client.sas turns the text into numbers and dates.
*/
%macro read_mapped_csv(client=, role=claims, path=, out=, missing_text=, place=);
  %global MAP_PROBLEM;
  %local n_columns n_targets n_unknown missing extra t targets own;
  %let MAP_PROBLEM =;
  %let extra =;
  %let n_columns = 0;
  %let n_targets = 0;
  /* The rows of the map for this kind of file. */
  %let own = client_id = "&client." and file_role = "&role.";
  %let targets = client_id = '*';
  %if &role. = members %then
    %let targets = &targets. and (file_role = 'members' or target_column = 'member_id');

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
      from work.column_map(where=(&targets.)) as base
        left join work.column_map(where=(&own.)) as own
          on base.target_column = own.target_column
        left join work._map_header as header
          on own.source_column = header.source_column
      order by base.target_column;
    create table work._map_conditions as
      select own.source_column, header.position, own.default_value
      from work.column_map(where=(&own. and target_column = '_CONDITION_')) as own
        left join work._map_header as header
          on own.source_column = header.source_column
      order by own.source_column;
    select count(*) into :n_unknown trimmed
      from work.column_map
      where &own.
        and target_column not in
          (select target_column from work.column_map where &targets.)
        and target_column not in ('_IGNORE_', '_CONDITION_');
    /* A new column may mean that the file changed or holds personal data, so
       someone should look first. The odd characters could break the message. */
    select coalescec(prxchange('s/[^\w .-]/_/', -1, strip(source_column)), 'a column without a name')
      into :extra separated by ' and '
      from work._map_header
      where source_column not in
        (select source_column from work.column_map where &own.);
  quit;

  data _null_;
    set work._map_columns work._map_conditions(in=is_condition) end=last;
    length missing $ 500;
    if is_condition then do;
      n_conditions + 1;
      target_column = cats('condition', n_conditions);
    end;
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
    %let MAP_PROBLEM = config/column_map.csv maps to a column that has no * row for a &role. file;
  %else %do;
    %if %length(&missing.) > 0 %then %let MAP_PROBLEM = missing column(s): &missing.;
    %if %length(&missing.) > 0 and %length(&extra.) > 0 %then %let MAP_PROBLEM = &MAP_PROBLEM. -;
    %if %length(&extra.) > 0 %then
      %let MAP_PROBLEM = &MAP_PROBLEM. not in config/column_map.csv: &extra.;
  %end;
  %if %length(&MAP_PROBLEM.) = 0 %then %do;
    /* REMEMBER: every text column takes its full width in each row. COMPRESS=YES
       leaves out the trailing blanks, which matters with many rows. */
    data &out.(drop=_column compress=yes);
      length client_id $ 32 source_row 8 row_sha256 $ 64
        %do t = 1 %to &n_targets.;
          raw_&&target&t.
        %end;
        $ 80;
      array _value{&n_columns.} $ 80 _temporary_;
      /* The name of a condition is kept as the label of its column. */
      %do t = 1 %to &n_targets.;
        %if %index(&&target&t., condition) = 1 %then %do;
          label raw_&&target&t. = "&&default&t.";
        %end;
      %end;
      infile "&path." dsd lrecl=32767 truncover firstobs=2;
      input @;
      _infile_ = compress(_infile_, '0D'x);
      if _infile_ = ' ' then delete;
      row_sha256 = hashing('sha256', _infile_);
      do _column = 1 to &n_columns.;
        input _value{_column} : $80. @;
        %if %length(&missing_text.) > 0 %then %do;
          if _value{_column} = "&missing_text." then _value{_column} = ' ';
        %end;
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
      %if %length(&place.) > 0 %then %do;
        raw_place_of_service = "&place.";
      %end;
    run;
  %end;

  proc datasets library=work nolist nowarn;
    delete _map_header _map_columns _map_conditions;
  quit;
%mend read_mapped_csv;
