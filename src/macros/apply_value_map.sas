/*
Purpose: Replace the codes in a client's text columns with their labels, such as
         1 with Male.
Inputs:  client= client_id in WORK.VALUE_MAP (see read_config.sas); data= dataset
         with a column RAW_<target> for each target column in the map.
Outputs: data= with labels instead of codes. A blank stays blank. Global
         VALUE_PROBLEM: the columns with a code that the map does not list, or
         blank when all is well. Conditions are left to stage_conditions.sas.
Usage:   %apply_value_map(client=client_c, data=work.source)
*/
%macro apply_value_map(client=, data=);
  %global VALUE_PROBLEM;
  %local n_targets t;
  %let VALUE_PROBLEM =;
  proc sort data=work.value_map(where=(client_id = "&client."
      and target_column ne '_CONDITION_')) out=work._codes;
    by target_column;
  run;
  proc sql noprint;
    select distinct target_column into :target1- from work._codes;
  quit;
  %let n_targets = &sqlobs.;

  %if &n_targets. > 0 %then %do;
    /* REMEMBER: CNTLIN= turns a table into formats, so the codes can stay in
       config/. The row with HLO = O says what every other value becomes. */
    data work._formats(keep=fmtname type start label hlo);
      length fmtname $ 32 type $ 1 start label $ 80 hlo $ 1;
      set work._codes;
      by target_column;
      fmtname = cats('map_', target_column);
      type = 'C';
      start = source_value;
      label = value_label;
      hlo = ' ';
      output;
      if last.target_column then do;
        start = ' ';
        label = '_UNKNOWN_';
        hlo = 'O';
        output;
      end;
    run;
    proc format cntlin=work._formats;
    run;

    /* The log is public, so a problem names the column and not the code. */
    data &data.(compress=yes drop=_:);
      set &data. end=last;
      length _problem $ 500;
      %do t = 1 %to &n_targets.;
        if raw_&&target&t. ne ' ' then
          raw_&&target&t. = put(raw_&&target&t., $map_&&target&t...);
        _unknown&t. + (raw_&&target&t. = '_UNKNOWN_');
      %end;
      if last then do;
        %do t = 1 %to &n_targets.;
          if _unknown&t. > 0 then _problem = catx(' and ', _problem,
            catx(' ', "&&target&t.", 'has a code that config/value_map.csv does not list in',
              _unknown&t., 'row(s)'));
        %end;
        call symputx('VALUE_PROBLEM', _problem, 'G');
      end;
    run;
    proc datasets library=work nolist nowarn;
      delete _formats;
    quit;
  %end;
  proc datasets library=work nolist nowarn;
    delete _codes;
  quit;
%mend apply_value_map;
