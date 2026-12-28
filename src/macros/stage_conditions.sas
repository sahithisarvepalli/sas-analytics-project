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
     PROC TRANSPOSE. VLABEL returns the label of the column in use. */
  data work._flags(keep=client_id member_id condition code);
    set &members.;
    length member_id 8 condition $ 50 code $ 80;
    array flag{*} raw_condition1-raw_condition&n_conditions.;
    member_id = input(compress(raw_member_id, , 'kd'), ?? 32.);
    do i = 1 to dim(flag);
      condition = vlabel(flag{i});
      code = flag{i};
      output;
    end;
  run;
  proc sql noprint;
    create table work._labels as
      select f.client_id, f.member_id, f.condition, v.value_label
      from work._flags as f
        left join work.value_map(where=(client_id = "&client."
            and target_column = '_CONDITION_')) as v
          on f.code = v.source_value;
    select count(*) into :n_unknown trimmed
      from work._labels
      where value_label not in ('Yes', 'No');
    create table &out. as
      select distinct client_id, member_id, condition
      from work._labels
      where value_label = 'Yes'
      order by client_id, member_id, condition;
  quit;
  %if &n_unknown. > 0 %then
    %let CONDITION_PROBLEM = &n_unknown. condition value(s) are not Yes or No in config/value_map.csv;
  proc datasets library=work nolist nowarn;
    delete _flags _labels;
  quit;
%mend stage_conditions;
