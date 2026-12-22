/*
Purpose: Mark the run as failed when SAS itself reported an error, such as a
         PROC SQL step that could not run. Without this only the problems our
         own checks look for would stop the pipeline.
Inputs:  source= the program that just ran. Reset SYSCC to 0 before it starts.
Outputs: PIPELINE_STATUS=FAILED and an ERROR line, or nothing.
Usage:   %let syscc = 0;
         ... run the program ...
         %fail_on_sas_error(source=load_staging)
*/
/* REMEMBER: SYSCC keeps the worst return code until it is reset: 0 is clean, 4
   a warning, more an error. SYSERR is replaced by every step, so it would miss
   an error in the middle of a program. */
%macro fail_on_sas_error(source=);
  %if &syscc. > 4 %then
    %pipeline_fail(source=&source., message=SAS reported an error in this step (SYSCC=&syscc.).);
%mend fail_on_sas_error;
