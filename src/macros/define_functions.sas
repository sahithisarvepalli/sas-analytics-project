/*
Purpose: Define the functions that more than one macro needs, so a rule is
         written once.
Inputs:  None.
Outputs: WORK.FUNCTIONS, and the CMPLIB option that lets DATA steps and PROC SQL
         find it. parse_id(text) returns the number in an ID: digits only, or
         letters and then digits, as in CLM123. Anything else is missing.
Usage:   %define_functions()
         member_id = parse_id(raw_member_id);
*/
/* REMEMBER: a macro writes code before the step runs; a PROC FCMP function runs
   once per row and is called like any SAS function. It cannot use INPUT with ??,
   so the text is checked first. */
%macro define_functions();
  /* Once per session. After changing a function, start a new session. */
  %if %sysfunc(exist(work.functions)) %then %return;
  proc fcmp outlib=work.functions.pipeline;
    function parse_id(raw $);
      length text $ 80;
      text = left(raw);
      start = indexc(text, '0123456789');
      if start = 0 then return(.);
      if countw(text, ' ') > 1 then return(.);
      if verify(substr(text, start), '0123456789 ') > 0 then return(.);
      /* REMEMBER: a SAS number is exact up to 15 digits. Two longer IDs could
         become the same number. */
      if lengthn(substr(text, start)) > 15 then return(.);
      if start > 1 then do;
        if verify(upcase(substr(text, 1, start - 1)), 'ABCDEFGHIJKLMNOPQRSTUVWXYZ ') > 0
          then return(.);
        /* A1 and A01 would become the same number. */
        if substr(text, start, 1) = '0' then return(.);
      end;
      return(input(substr(text, start), 15.));
    endsub;
  run;
  quit;
  options cmplib=work.functions;
%mend define_functions;
