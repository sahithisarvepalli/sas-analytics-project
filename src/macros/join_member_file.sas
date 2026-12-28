/*
Purpose: Add the member details to each claim, for a client whose members are in
         a file of their own.
Inputs:  claims=, members= datasets from read_mapped_csv.sas, with role=claims
         and role=members.
Outputs: out= the claims in the same order, with the RAW_ columns of members=
         filled in, except the conditions. Global JOIN_PROBLEM: why the files do
         not fit together, or blank when every claim has one member.
Usage:   %join_member_file(claims=work.claims, members=work.members, out=work.source)
*/
%macro join_member_file(claims=, members=, out=);
  %global JOIN_PROBLEM;
  %local n_repeated n_missing columns quoted;
  %let JOIN_PROBLEM =;
  proc sql noprint;
    select count(*) - count(distinct raw_member_id) into :n_repeated trimmed from &members.;
    select name, quote(strip(name)) into :columns separated by ' ', :quoted separated by ', '
      from dictionary.columns
      where libname = "%upcase(%scan(&members., 1, .))"
        and memname = "%upcase(%scan(&members., 2, .))"
        and lowcase(name) like 'raw^_%' escape '^'
        and lowcase(name) not like 'raw^_condition%' escape '^'
        and lowcase(name) ne 'raw_member_id';
  quit;
  %if &n_repeated. > 0 %then %do;
    %let JOIN_PROBLEM = &n_repeated. row(s) in the members file repeat a member ID or have none;
    %return;
  %end;

  /* REMEMBER: a hash object holds the small table in memory and looks each claim
     up in it. The large table needs no sort and keeps its order. FIND returns 0
     when it finds the key, and then fills in the data columns. */
  data &out.(compress=yes drop=_n_missing);
    if _n_ = 1 then do;
      declare hash member(dataset: "&members.(keep=raw_member_id &columns.)");
      member.defineKey('raw_member_id');
      member.defineData(&quoted.);
      member.defineDone();
    end;
    set &claims. end=last;
    if member.find() ne 0 then _n_missing + 1;
    if last then call symputx('n_missing', _n_missing, 'L');
  run;
  %if &n_missing. > 0 %then
    %let JOIN_PROBLEM = &n_missing. claim(s) have a member who is not in the members file;
%mend join_member_file;
