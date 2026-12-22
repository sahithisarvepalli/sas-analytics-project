/*
Purpose: Find a percentile the way NumPy, R and Excel do by default: when it
         falls between two values, interpolate between them (type 7).
Inputs:  data= dataset; var= numeric variable; p= 0 to 1. Missing values are
         left out.
Outputs: Global QUANTILE, blank when there are no values.
Usage:   %quantile_linear(data=work.members, var=paid_total, p=0.9)
*/
/* REMEMBER: none of the five PCTLDEF= methods in PROC UNIVARIATE is type 7.
   For 1, 2, 3, 4 and p=0.9 the default gives 4, and type 7 gives 3.7. */
%macro quantile_linear(data=, var=, p=);
  %global QUANTILE;
  %let QUANTILE =;
  proc sort data=&data.(keep=&var. where=(&var. is not missing)) out=work._quantile;
    by &var.;
  run;
  data _null_;
    if _n_values = 0 then stop;
    /* ROUND removes the noise of 0.9 in binary, such as 8.9999999999. */
    _position = round((_n_values - 1) * &p., 1e-9);
    _low_row = floor(_position) + 1;
    _high_row = min(_low_row + 1, _n_values);
    set work._quantile point=_low_row nobs=_n_values;
    _low = &var.;
    set work._quantile point=_high_row;
    call symputx('QUANTILE',
      put(_low + (_position - _low_row + 1) * (&var. - _low), best32.), 'G');
    stop;
  run;
  proc datasets library=work nolist nowarn;
    delete _quantile;
  quit;
%mend quantile_linear;
