/*
Purpose: Replace the saved star schema, but only after every check passed.
Inputs:  out= library to replace the tables in. Global DW_PROBLEM and the WORK
         tables from build_star_schema.sas and check_star_schema.sas.
Outputs: FACT_CLAIMS, DIM_MEMBER, DIM_PROVIDER, DIM_DATE and DW_CHECKS in the
         out= library. Nothing changes there when DW_PROBLEM is not blank.
Usage:   %replace_star_schema(out=dw)
*/
%macro replace_star_schema(out=);
  %if %length(&DW_PROBLEM.) > 0 %then %do;
    %put NOTE: [replace_star_schema] A check failed, so the saved tables were kept.;
    %return;
  %end;
  proc copy in=work out=&out. memtype=data;
    select fact_claims dim_member dim_provider dim_date dw_checks;
  run;
  quit;
%mend replace_star_schema;
