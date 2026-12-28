/*
Purpose: Test the macros behind the Kaggle download without the network: zip
         extraction, CSV checks and the login header. Also test that a SAS
         error fails the run.
Inputs:  src/macros/, through pipeline_config.sas. Makes its own files in the
         WORK folder; the login in it is made up.
Outputs: One "NOTE: [test_fetch_macros] PASS" line per case, or an ERROR line
         with FAIL. Case 9 causes one error on purpose:
         EXPECT-LOG: 1 ERROR SAS reported an error in this step
Usage:   %save_log(tests/test_fetch_macros) in ondemand/save_logs.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";
%let TEST_DIR = %sysfunc(pathname(work));

%let TEST_NAME = test_fetch_macros;

/* A zip whose CSV sits in a folder, with a comma inside a quoted value. */
filename _tzip zip "&TEST_DIR./test_fetch.zip" member="inner/sample.csv";
data _null_;
  file _tzip;
  put 'Age,Hospital,Billing Amount';
  put '30,"Smith, Jones and Sons",100.25';
  put '41,Lee LLC,-20.5';
run;
filename _tzip clear;

%extract_from_zip(zip=&TEST_DIR./test_fetch.zip, member=sample.csv, out=&TEST_DIR./sample.csv)
%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age|Billing Amount, rows=2)
%expect(case=1 a CSV inside a zip folder is extracted and passes, actual=&CSV_PROBLEM., expected=)

%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age|Region, rows=2)
%expect(case=2 missing column is named, actual=&CSV_PROBLEM., expected=missing column(s) Region)

%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age, rows=3)
%expect(case=3 wrong row count is reported, actual=&CSV_PROBLEM.,
        expected=2 rows where config/source_files.csv expects 3)

%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age, rows=2, sha256=0)
%expect(case=4 a changed file is reported, actual=&CSV_PROBLEM.,
        expected=SHA-256 differs from config/source_files.csv)

%extract_from_zip(zip=&TEST_DIR./test_fetch.zip, member=other.csv, out=&TEST_DIR./other.csv)
%expect(case=5 absent member is reported, actual=&EXTRACT_OK., expected=0)

/* Login headers, from made-up logins. */
%macro login_header(username=, key=);
  %global LOGIN_HEADER;
  data _null_;
    file "&TEST_DIR./login.json";
    put '{"username":"' "&username." '","key":"' "&key." '"}';
  run;
  %read_kaggle_login(file=&TEST_DIR./login.json, out=work.test_login)
  data _null_;
    set work.test_login;
    call symputx('LOGIN_HEADER', authorization, 'G');
  run;
%mend login_header;

%login_header(username=user, key=key)
%expect(case=6 key becomes a Basic header, actual=&LOGIN_HEADER., expected=Basic dXNlcjprZXk=)
%login_header(username=user, key=KGAT_demo)
%expect(case=7 token becomes a Bearer header, actual=&LOGIN_HEADER., expected=Bearer KGAT_demo)

/* SYSCC is set by hand to the code of a failed step. A real error could switch
   the session to syntax checking, and the pipeline runs in the same session. */
%let syscc = 4;
%fail_on_sas_error(source=test_warning)
%expect(case=8 a warning does not fail the run, actual=&PIPELINE_STATUS., expected=OK)
%let syscc = 1012;
%fail_on_sas_error(source=test_error)
%expect(case=9 an error that no check looks for fails the run, actual=&PIPELINE_STATUS.,
  expected=FAILED)
/* Leave the session clean for the program that runs next. */
%let syscc = 0;
%let PIPELINE_STATUS = OK;
