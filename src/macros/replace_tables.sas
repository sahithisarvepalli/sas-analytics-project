/*
Purpose: Replace saved tables all at once: write every new table beside the
         old ones first, then swap them in only when SAS reported no error.
Inputs:  in= library of the new tables; out= library to replace them in;
         tables= their names, the same in both.
Outputs: The tables in out=. When SAS reports an error while they are written,
         the saved tables are kept, the new copies are deleted and
         PIPELINE_STATUS=FAILED.
Usage:   %replace_tables(in=work, out=kpi, tables=kpis monthly)
*/
/* REMEMBER: one PROC COPY or DATA step per table replaces the tables one at a
   time, so a failure half way leaves old and new tables side by side. Renaming
   in PROC DATASETS changes names only, so the swap at the end is quick. */
%macro replace_tables(in=, out=, tables=);
  %local i n;
  %let n = %sysfunc(countw(&tables.));
  %do i = 1 %to &n.;
    data &out.._new_%scan(&tables., &i.);
      set &in..%scan(&tables., &i.);
    run;
  %end;
  %if &syscc. > 4 %then %do;
    proc datasets library=&out. nolist nowarn;
      delete %do i = 1 %to &n.; _new_%scan(&tables., &i.) %end;;
    quit;
    %pipeline_fail(source=replace_tables,
      message=SAS reported an error (SYSCC=&syscc.) while writing to &out.%str(,) so the saved tables were kept.)
    %return;
  %end;
  proc datasets library=&out. nolist nowarn;
    delete &tables.;
    change %do i = 1 %to &n.; _new_%scan(&tables., &i.) = %scan(&tables., &i.) %end;;
  quit;
%mend replace_tables;
