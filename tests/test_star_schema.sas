/*
Purpose: Test the star schema where it can go wrong: shared IDs, leap years,
         old claims, broken and repeated keys, checks cut short by an error, and
         an error while the saved tables are replaced.
Inputs:  src/macros/, through pipeline_config.sas. Makes its own tables.
Outputs: One "NOTE: [test_star_schema] PASS" line per case, or an ERROR line
         with FAIL. Saves tables only in a folder under WORK. Case 9 causes one
         error on purpose:
         EXPECT-LOG: 1 ERROR SAS reported an error (SYSCC=1012) while writing to t_saved
Usage:   %save_log(tests/test_star_schema) in ondemand/save_logs.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";
%let TEST_NAME = test_star_schema;

/* Clients a and b both have claim 1, member 1 and provider 1. */
data work.t_member(keep=client_id member_id dob age gender region)
     work.t_provider(keep=client_id provider_id specialty in_network provider_region)
     work.t_claim(drop=dob age gender region specialty in_network provider_region);
  length client_id $ 32 claim_id member_id provider_id service_date dob age 8 gender $ 10
         region $ 50 specialty $ 80 in_network 8 provider_region $ 50
         billed_amount allowed_amount paid_amount 8 diagnosis_code procedure_code $ 8
         place_of_service $ 20;
  claim_id = 1;
  member_id = 1;
  provider_id = 1;
  service_date = '29FEB2024'd;
  dob = '15JAN1980'd;
  age = 44;
  gender = 'U';
  region = 'East';
  specialty = 'Unknown';
  in_network = 1;
  provider_region = 'East';
  billed_amount = 0;
  allowed_amount = 0;
  paid_amount = 10;
  diagnosis_code = 'Z00';
  procedure_code = '99213';
  place_of_service = 'Office';
  do client_id = 'a', 'b';
    output;
  end;
run;

%build_star_schema(claims=work.t_claim, members=work.t_member, providers=work.t_provider,
  as_of=2024-02-29)
%check_star_schema(claims=work.t_claim)
%expect(case=1 clients can share IDs, actual=&DW_PROBLEM., expected=)

/* Save the good tables; case 5 checks that a broken load keeps them. */
%let T_WORK = %sysfunc(pathname(work));
%make_folders(root=&T_WORK., path=saved)
libname t_saved "&T_WORK./saved";
%replace_star_schema(out=t_saved)

proc sql noprint;
  select catx(' ', year, month_num, month_name, quarter, day_of_week) into :LEAP_DAY trimmed
    from work.dim_date where date_key = '29FEB2024'd;
  select put(max(date_key), yymmdd10.) into :LAST_DAY trimmed from work.dim_date;
quit;
%expect(case=2 a leap day has its own date row, actual=&LEAP_DAY., expected=2024 2 February 1 Thursday)
%expect(case=3 a run on 29 February ends on 28 February, actual=&LAST_DAY., expected=2025-02-28)

/* Client b points to a member, provider and date that do not exist. */
data work.t_broken;
  set work.t_claim;
  if client_id = 'b' then do;
    member_id = 2;
    provider_id = .;
    service_date = '31DEC2030'd;
  end;
run;
%build_star_schema(claims=work.t_broken, members=work.t_member, providers=work.t_provider,
  as_of=2024-02-29)
%check_star_schema(claims=work.t_broken)
%expect(case=4 broken keys are counted, actual=&DW_PROBLEM.,
  expected=1 claims without a member and 1 claims without a provider and 1 claims without a date)

%replace_star_schema(out=t_saved)
proc sql noprint;
  select count(*) into :KEPT trimmed
    from t_saved.fact_claims where member_id = 1 and date_key = '29FEB2024'd;
quit;
%expect(case=5 a broken load keeps the saved tables, actual=&KEPT., expected=2)

data work.t_twice;
  set work.t_member work.t_member(where=(client_id = 'a'));
run;
%build_star_schema(claims=work.t_claim, members=work.t_twice, providers=work.t_provider,
  as_of=2024-02-29)
%check_star_schema(claims=work.t_claim)
%expect(case=6 a repeated member is counted, actual=&DW_PROBLEM.,
  expected=1 duplicate member keys)

data work.t_old;
  set work.t_claim;
  if client_id = 'b' then service_date = '27NOV2008'd;
run;
%build_star_schema(claims=work.t_old, members=work.t_member, providers=work.t_provider,
  as_of=2024-02-29)
%check_star_schema(claims=work.t_old)
%expect(case=7 a claim from before 2010 has its date, actual=&DW_PROBLEM., expected=)

/* SYSCC is set by hand to the code of a failed step, as in test_fetch_macros.sas.
   The tables are good, so only the error can make the check fail. */
%build_star_schema(claims=work.t_claim, members=work.t_member, providers=work.t_provider,
  as_of=2024-02-29)
%let syscc = 1012;
%check_star_schema(claims=work.t_claim)
%let syscc = 0;
%let NAMES_ERROR = %eval(%index(%superq(DW_PROBLEM), %str(SYSCC=1012)) > 0);
%expect(case=8 a SAS error fails the checks even when they count no failures,
  actual=&NAMES_ERROR., expected=1)

/* WORK has one claim and the saved table two, so the count shows which is there.
   The tables in WORK are good, so only the error can stop the swap. */
data work.fact_claims;
  set work.fact_claims(obs=1);
run;
%let syscc = 1012;
%replace_tables(in=work, out=t_saved, tables=fact_claims dim_date)
%let syscc = 0;
%let SWAP_STATUS = &PIPELINE_STATUS.;
%let PIPELINE_STATUS = OK;
proc sql noprint;
  select count(*) into :SAVED_AFTER trimmed from t_saved.fact_claims;
  select count(*) into :LEFT_OVER trimmed from dictionary.tables
    where libname = 'T_SAVED' and memname like '_NEW_%';
quit;
%expect(case=9 an error while writing keeps every saved table and no half-written copy,
  actual=&SWAP_STATUS. &LEFT_OVER. &SAVED_AFTER., expected=FAILED 0 2)

%replace_tables(in=work, out=t_saved, tables=fact_claims dim_date)
proc sql noprint;
  select count(*) into :SAVED_AFTER trimmed from t_saved.fact_claims;
  select count(*) into :LEFT_OVER trimmed from dictionary.tables
    where libname = 'T_SAVED' and memname like '_NEW_%';
quit;
%expect(case=10 a good run replaces tables that are already saved,
  actual=&PIPELINE_STATUS. &LEFT_OVER. &SAVED_AFTER., expected=OK 0 1)
