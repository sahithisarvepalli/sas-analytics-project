/*
Purpose: Test the macros behind the Kaggle download without the network: zip
         extraction, CSV checks and the login header.
Inputs:  src/macros/, through pipeline_config.sas. Makes its own files in the
         WORK folder; the login in it is made up.
Outputs: One "NOTE: [test_fetch_macros] PASS" line per case, or an ERROR line
         with FAIL.
Usage:   %save_log(tests/test_fetch_macros) in ondemand/save_logs.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";
%let TEST_DIR = %sysfunc(pathname(work));

%macro expect(case=, actual=, expected=);
  %if %superq(actual) = %superq(expected) %then
    %put NOTE: [test_fetch_macros] PASS &case.;
  %else
    %put %str(E)RROR: [test_fetch_macros] FAIL &case.: expected [&expected.], got [&actual.];
%mend expect;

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
%expect(case=1 member found inside a folder, actual=&EXTRACT_OK., expected=1)

%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age|Billing Amount, rows=2)
%expect(case=2 good file has no problem, actual=&CSV_PROBLEM., expected=)
%expect(case=3 header is not counted as a row, actual=&CSV_ROWS., expected=2)
%expect(case=4 sha256 is 64 characters, actual=%length(&CSV_SHA256.), expected=64)

%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age|Region, rows=2)
%expect(case=5 missing column is named, actual=&CSV_PROBLEM., expected=missing column(s) Region)

%check_csv_file(path=&TEST_DIR./sample.csv, columns=Age, rows=3)
%expect(case=6 wrong row count is reported, actual=&CSV_PROBLEM.,
        expected=2 rows where config/datasets.csv expects 3)

%extract_from_zip(zip=&TEST_DIR./test_fetch.zip, member=other.csv, out=&TEST_DIR./other.csv)
%expect(case=7 absent member is reported, actual=&EXTRACT_OK., expected=0)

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
%expect(case=8 key becomes a Basic header, actual=&LOGIN_HEADER., expected=Basic dXNlcjprZXk=)
%login_header(username=user, key=KGAT_demo)
%expect(case=9 token becomes a Bearer header, actual=&LOGIN_HEADER., expected=Bearer KGAT_demo)

/* A failed step is remembered. Its ERROR line is the point of the case.
EXPECT-LOG: 1 ERROR [test_case_10]
*/
%pipeline_fail(source=test_case_10, message=expected by this test.)
%expect(case=10 failure sets the status, actual=&PIPELINE_STATUS., expected=FAILED)
