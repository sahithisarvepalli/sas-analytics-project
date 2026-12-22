/*
Purpose: Record that a step failed. Later steps are skipped, and the program
         still reaches its end, so the saved log is closed properly.
Inputs:  source= program or macro name; message= what went wrong and what to
         do. Quote a comma in the message with %str(,).
Outputs: An ERROR line and PIPELINE_STATUS=FAILED (global).
Usage:   %pipeline_fail(source=fetch_kaggle_data, message=File not found.)
*/
%macro pipeline_fail(source=, message=);
  %global PIPELINE_STATUS;
  %let PIPELINE_STATUS = FAILED;
  %put %str(E)RROR: [&source.] &message.;
%mend pipeline_fail;
