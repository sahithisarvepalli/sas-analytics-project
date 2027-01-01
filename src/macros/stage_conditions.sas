/*
Purpose: List the chronic conditions of each member, one row per condition that
         the member has.
Inputs:  client= client_id in WORK.VALUE_MAP (see read_config.sas); members=
         dataset from read_mapped_csv.sas with role=members, or blank for a
         client without a members file.
Outputs: out= CLIENT_ID, MEMBER_ID and CONDITION. It has no rows when the client
         has no conditions. Global CONDITION_PROBLEM: why the codes cannot be
         used, or blank when all is well.
Usage:   %stage_conditions(client=client_c, members=work.members, out=work.conditions)
*/
%macro stage_conditions(client=, members=, out=);
  %global CONDITION_PROBLEM;
  %local n_conditions n_unknown;
  %let CONDITION_PROBLEM =;
  %let n_conditions = 0;
  %let n_unknown = 0;
  %if %length(&members.) > 0 %then %do;
    proc sql noprint;
      select count(*) into :n_conditions trimmed
        from dictionary.columns
        where libname = "%upcase(%scan(&members., 1, .))"
          and memname = "%upcase(%scan(&members., 2, .))"
          and lowcase(name) like 'raw^_condition%' escape '^';
    quit;
  %end;
  %if &n_conditions. = 0 %then %do;
    data &out.;
      length client_id $ 32 member_id 8 condition $ 50;
      call missing(client_id, member_id, condition);
      stop;
    run;
    %return;
  %end;

  /* REMEMBER: an array and OUTPUT turn one wide row into several long ones, like
     PROC TRANSPOSE. VLABEL returns the label of the column in use. The hash object
     holds the few labels in memory, so no table with every member and condition
     is written first. */
  data &out.(keep=client_id member_id condition);
    length source_value value_label $ 80;
    if _n_ = 1 then do;
      declare hash labels(dataset:
        "work.value_map(where=(client_id = '&client.' and target_column = '_CONDITION_'))");
      labels.defineKey('source_value');
      labels.defineData('value_label');
      labels.defineDone();
      call missing(source_value, value_label);
    end;
    set &members. end=last;
    length member_id 8 condition $ 50;
    array flag{*} raw_condition1-raw_condition&n_conditions.;
    member_id = parse_id(raw_member_id);
    do i = 1 to dim(flag);
      condition = vlabel(flag{i});
      if labels.find(key: flag{i}) ne 0 then _n_unknown + 1;
      else if value_label = 'Yes' then output;
      else if value_label ne 'No' then _n_unknown + 1;
    end;
    if last then call symputx('n_unknown', _n_unknown, 'L');
  run;
  proc sort data=&out. nodupkey;
    by client_id member_id condition;
  run;
  %if &n_unknown. > 0 %then
    %let CONDITION_PROBLEM = &n_unknown. condition value(s) are not Yes or No in config/value_map.csv;
%mend stage_conditions;
