/*
Purpose: Compare two values in a SAS test and write one line for CI.
Inputs:  case= number and description; actual=, expected= values. Global
         TEST_NAME, set by the test. They must not
         hold a comma.
Outputs: "NOTE: [<test>] PASS <case>", or an ERROR line with FAIL.
Usage:   %let TEST_NAME = test_staging;
         %expect(case=1 two rows, actual=&rows., expected=2)
*/
%macro expect(case=, actual=, expected=);
  %if %superq(actual) = %superq(expected) %then
    %put NOTE: [&TEST_NAME.] PASS &case.;
  %else
    %put %str(E)RROR: [&TEST_NAME.] FAIL &case.: expected [%superq(expected)], got [%superq(actual)];
%mend expect;
