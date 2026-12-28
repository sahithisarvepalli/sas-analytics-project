/*
Purpose: Put a small table into macro variables, so a macro can loop over its
         rows.
Inputs:  data= table with text columns.
Outputs: One global per column and row, named after the column and the row
         number, such as CLIENT_ID1, CLIENT_ID2. The global named in count=
         gets the number of rows, and keeps its value when there are none.
Usage:   %make_numbered_vars(data=work.datasets, count=N_CLIENTS)
*/
%macro make_numbered_vars(data=, count=);
  data _null_;
    set &data.;
    array setting{*} _character_;
    do i = 1 to dim(setting);
      call symputx(cats(vname(setting{i}), _n_), setting{i}, 'G');
    end;
    call symputx("&count.", _n_, 'G');
  run;
%mend make_numbered_vars;
