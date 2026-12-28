/*
Purpose: Add one column of 1 and 0 per chronic condition, for the model.
Inputs:  data= one row per member of one client, with MEMBER_ID; conditions=
         dataset from stage_conditions.sas, with one or more clients in it;
         client= client_id to use.
Outputs: out= data= with HAS_CONDITION1, 2 and so on, in the order of the
         condition names. Global CONDITION_FLAGS: the names of those columns,
         or blank for a client without conditions. One NOTE per column says
         which condition it is.
Usage:   %add_condition_flags(data=work.base, conditions=staging.member_condition,
                              client=client_c, out=work.members)
*/
%macro add_condition_flags(data=, conditions=, client=, out=);
  %global CONDITION_FLAGS;
  %local i n_conditions;
  %let CONDITION_FLAGS =;
  proc sql noprint;
    select distinct condition into :condition1- from &conditions.
      where client_id = "&client.";
  quit;
  %let n_conditions = &sqlobs.;

  proc sql;
    create table work._flags as
      select member_id, count(*) as n_conditions
        %do i = 1 %to &n_conditions.;
          , max(condition = "&&condition&i.") as has_condition&i.
        %end;
      from &conditions.
      where client_id = "&client."
      group by member_id;
    create table &out. as
      select d.*
        %do i = 1 %to &n_conditions.;
          , coalesce(f.has_condition&i., 0) as has_condition&i.
        %end;
      from &data. as d
        left join work._flags as f on d.member_id = f.member_id;
  quit;
  %do i = 1 %to &n_conditions.;
    %let CONDITION_FLAGS = &CONDITION_FLAGS. has_condition&i.;
    %put NOTE: [add_condition_flags] has_condition&i. is &&condition&i..;
  %end;
  proc datasets library=work nolist nowarn;
    delete _flags;
  quit;
%mend add_condition_flags;
