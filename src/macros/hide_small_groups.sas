/*
Purpose: Leave out the groups that are too small to publish: a count of 1 to 10
         members could point to one person. A member can have many claims, so
         counting claims alone is not enough.
Inputs:  data= summary table with CLIENT_ID and MEMBERS; client= client_id to
         keep; by= the columns it is grouped by, outermost first, or blank;
         order_by= how to sort the result, the same as by= when blank.
Outputs: out= the rows that can be published, sorted by order_by=
         and without MEMBERS. Globals VISIBLE_ROWS and HIDDEN_ROWS.
Usage:   %hide_small_groups(data=kpi.monthly, client=client_a, out=work.export,
                            by=month member_region)
         checks the months first, then the regions inside each month.
*/
/* REMEMBER: hiding one small group is not enough, because the total minus the
   visible groups gives it away. Leave out the next smallest too, until the
   hidden groups together have enough members. */
%macro hide_small_groups(data=, client=, by=, order_by=, out=, min_members=11);
  %global VISIBLE_ROWS HIDDEN_ROWS;
  %local depths depth column outer keys match n_rows dsid has_members;
  %let dsid = %sysfunc(open(&data.));
  %let has_members = %sysfunc(varnum(&dsid., members));
  %let dsid = %sysfunc(close(&dsid.));
  %if %length(&order_by.) = 0 %then %let order_by = &by.;
  %let depths = 0;
  %if %length(&by.) > 0 %then %let depths = %sysfunc(countw(&by.));

  data work._visible0;
    set &data.;
    where client_id = "&client.";
  run;

  %let outer = client_id;
  %let keys = client_id;
  %let match = a.client_id = b.client_id;
  %do depth = 1 %to &depths.;
    %let column = %scan(&by., &depth.);
    %let keys = &keys., &column.;
    %let match = &match. and a.&column. = b.&column.;
    /* A member can be in several rows of a group, so the largest row is the
       number of members that the group has for certain. A sum could be too high. */
    proc sql;
      create table work._sizes as
        select &keys., max(members) as group_members
        from work._visible%eval(&depth. - 1)
        group by &keys.;
    quit;
    proc sort data=work._sizes;
      by &outer. group_members &column.;
    run;
    data work._sizes;
      set work._sizes;
      by &outer.;
      if first.%scan(&outer., -1) then smaller = 0;
      big_enough = (group_members >= &min_members. and (smaller = 0 or smaller >= &min_members.));
      retain smaller;
      smaller = max(smaller, group_members);
    run;
    proc sql;
      create table work._visible&depth. as
        select a.*
        from work._visible%eval(&depth. - 1) as a
          inner join work._sizes as b on &match.
        where b.big_enough = 1;
    quit;
    %let outer = &outer. &column.;
  %end;

  proc sort data=work._visible&depths. out=&out.
    %if &has_members. > 0 %then (drop=members); ;
    by client_id &order_by.;
  run;
  proc sql noprint;
    select count(*) into :n_rows trimmed from work._visible0;
    select count(*) into :VISIBLE_ROWS trimmed from &out.;
  quit;
  %let HIDDEN_ROWS = %eval(&n_rows. - &VISIBLE_ROWS.);

  proc datasets library=work nolist nowarn;
    delete _sizes _visible0-_visible&depths.;
  quit;
%mend hide_small_groups;
