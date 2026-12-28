/*
Purpose: Test the column mapping and the staging rules where they can go
         wrong: commas in names, half cents, ages, repeated IDs, bad files, and
         members in a file of their own.
Inputs:  src/macros/ and config/, through pipeline_config.sas. Makes its own
         files in the WORK folder.
Outputs: One "NOTE: [test_staging] PASS" line per case, or an ERROR line with
         FAIL.
Usage:   %save_log(tests/test_staging) in ondemand/save_logs.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";
%let TEST_NAME = test_staging;
%let TEST_DIR = %sysfunc(pathname(work));
%read_config()

/* Four rows in client_b's layout. The last name ends with a comma. */
data _null_;
  file "&TEST_DIR./edge.csv";
  put 'Name,Age,Gender,Date of Admission,Hospital,Billing Amount';
  put '"Ann, A",0,Male,2024-01-31,"Smith, Jones and Sons",100.005';
  put 'Bob,18,Female,2022-02-01,Lee LLC,-20.555';
  put 'Cy,19,Female,2020-12-31,"Rogers and Vang,",18856.281305978155';
  put 'Di,85,Male,2023-06-30,Lee LLC,1.005';
run;
%read_mapped_csv(client=client_b, path=&TEST_DIR./edge.csv, out=work.edge_source)
%stage_client(source=work.edge_source, claims=work.edge_claim, members=work.edge_member,
  providers=work.edge_provider, as_of=2026-12-08)

/* A bar stands in for the comma, which would split the %expect arguments. */
data _null_;
  set work.edge_member;
  call symputx(cats('REGION', member_id), translate(region, '|', ','), 'G');
  call symputx(cats('AGE', member_id), age, 'G');
run;
data _null_;
  set work.edge_claim;
  call symputx(cats('PAID', claim_id), put(paid_amount, 12.2), 'G');
  call symputx('PLACE', place_of_service, 'G');
run;
%expect(case=1 commas inside and at the end of a name are kept, actual=&REGION1. &REGION3.,
        expected=Smith| Jones and Sons Rogers and Vang|)
%expect(case=2 half cents round away from zero, actual=&PAID1. &PAID2. &PAID4.,
        expected=100.01 -20.56 1.01)
%expect(case=3 ages survive the birth date round trip, actual=&AGE1. &AGE2. &AGE3. &AGE4.,
        expected=0 18 19 85)
%expect(case=4 a client default beats the common default, actual=&PLACE., expected=Hospital)

/* A file with real IDs and birth dates, and member 7 and provider 3 twice. */
data work.column_map;
  set work.column_map end=last;
  output;
  if last then do;
    client_id = 'ids';
    file_role = 'claims';
    default_value = ' ';
    do target_column = 'claim_id', 'member_id', 'dob', 'provider_id', 'in_network', 'smoker',
        'paid_amount';
      source_column = target_column;
      output;
    end;
  end;
run;
data _null_;
  file "&TEST_DIR./ids.csv";
  put 'claim_id,member_id,dob,provider_id,in_network,smoker,paid_amount';
  put '51,7,1980-01-15,3,False,yes,10';
  put '52,7,1990-01-01,3,True,no,20';
  put '53,8,2000-02-29,4,True,no,30';
run;
%read_mapped_csv(client=ids, path=&TEST_DIR./ids.csv, out=work.ids_source)
%stage_client(source=work.ids_source, claims=work.ids_claim, members=work.ids_member,
  providers=work.ids_provider, as_of=2026-12-08)
%let IDS_CHECKS = &STAGE_CHECKS.;
proc sql noprint;
  select count(*), max(age) into :MEMBERS trimmed, :OLDEST trimmed from work.ids_member;
  select count(*), sum(in_network) into :PROVIDERS trimmed, :IN_NETWORK trimmed
    from work.ids_provider;
  select smoker into :SMOKERS separated by ' ' from work.ids_member order by member_id;
  select distinct smoker into :NOT_IN_FILE trimmed from work.edge_member;
quit;
%expect(case=5 a repeated member keeps the first birth date, actual=&MEMBERS. &OLDEST.,
        expected=2 46)
%expect(case=6 a repeated provider keeps the first network, actual=&PROVIDERS. &IN_NETWORK.,
        expected=2 1)

/* A file that cannot be used lists every problem. Row 3 has two. */
data _null_;
  file "&TEST_DIR./bad.csv";
  put 'Age,Gender,Date of Admission,Hospital,Billing Amount';
  put '40,Male,2024-01-31,Lee LLC,10';
  put '41,Male,2024-13-31,Lee LLC,10';
  put 'old,Male,2024-01-31,Lee LLC,ten';
  put '43,Male,2024-02-30,Lee LLC,10';
run;
%read_mapped_csv(client=client_b, path=&TEST_DIR./bad.csv, out=work.bad_source)
%stage_client(source=work.bad_source, claims=work.bad_claim, members=work.bad_member,
  providers=work.bad_provider, as_of=2026-12-08)
data _null_;
  length expected $ 300;
  expected = catx(' - ', 'service_date is not YYYY-MM-DD in 2 row(s) such as 2 4',
    'paid_amount is not a number in 1 row(s) such as 3',
    'age is not a number in 1 row(s) such as 3');
  call symputx('ALL_PROBLEMS', expected, 'G');
run;
%expect(case=7 every broken rule is listed with its rows, actual=&STAGE_PROBLEM.,
  expected=&ALL_PROBLEMS.)

data _null_;
  file "&TEST_DIR./short.csv";
  put 'Age,Gender,Admitted,Billing Amount,"Copay, USD"';
  put '40,Male,2024-01-31,10,5';
run;
%read_mapped_csv(client=client_b, path=&TEST_DIR./short.csv, out=work.short_source)
data _null_;
  length expected $ 300;
  expected = catx(' - ', 'missing column(s): Hospital and Date of Admission',
    'not in config/column_map.csv: Admitted and Copay_ USD');
  call symputx('ALL_PROBLEMS', expected, 'G');
run;
%expect(case=8 every missing and every new column is listed, actual=&MAP_PROBLEM.,
  expected=&ALL_PROBLEMS.)

/* Without a run date every birth date would be missing. */
%stage_client(source=work.edge_source, claims=work.no_claim, members=work.no_member,
  providers=work.no_provider, as_of=)
%expect(case=9 a blank run date is refused, actual=&STAGE_PROBLEM., expected=as_of is blank)

%expect(case=10 smoking is read from the file and unknown without a column,
  actual=&SMOKERS. &NOT_IN_FILE., expected=Yes No Unknown)

data _null_;
  file "&TEST_DIR./smoker.csv";
  put 'claim_id,member_id,dob,provider_id,in_network,smoker,paid_amount';
  put '51,7,1980-01-15,3,True,no,10';
  put '52,8,2000-02-29,4,True,sometimes,20';
run;
%read_mapped_csv(client=ids, path=&TEST_DIR./smoker.csv, out=work.smoker_source)
%stage_client(source=work.smoker_source, claims=work.smoker_claim, members=work.smoker_member,
  providers=work.smoker_provider, as_of=2026-12-08)
%expect(case=11 a smoking status that is not yes or no is refused, actual=&STAGE_PROBLEM.,
  expected=smoker is not yes or no in 1 row(s) such as 2)

%expect(case=12 a member and a provider with two sets of details are counted, actual=&IDS_CHECKS.,
  expected=repeated_rows=0 negative_paid=0 member_conflicts=1 provider_conflicts=1)

/* Rows 1 and 3 are the same. Without a claim ID they may be two real claims. */
data _null_;
  file "&TEST_DIR./twice.csv";
  put 'Age,Gender,Date of Admission,Hospital,Billing Amount';
  put '40,Male,2024-01-31,Lee LLC,10';
  put '41,Male,2024-01-31,Lee LLC,-5';
  put '40,Male,2024-01-31,Lee LLC,10';
run;
%read_mapped_csv(client=client_b, path=&TEST_DIR./twice.csv, out=work.twice_source)
%stage_client(source=work.twice_source, claims=work.twice_claim, members=work.twice_member,
  providers=work.twice_provider, as_of=2026-12-08)
%expect(case=13 a repeated row without a claim ID is counted and kept,
  actual=&STAGE_PROBLEM.&STAGE_CHECKS.,
  expected=repeated_rows=1 negative_paid=1 member_conflicts=0 provider_conflicts=0)

data _null_;
  file "&TEST_DIR./same_id.csv";
  put 'claim_id,member_id,dob,provider_id,in_network,smoker,paid_amount';
  put '51,7,1980-01-15,3,True,no,10';
  put '51,7,1980-01-15,3,True,no,20';
run;
%read_mapped_csv(client=ids, path=&TEST_DIR./same_id.csv, out=work.same_source)
%stage_client(source=work.same_source, claims=work.same_claim, members=work.same_member,
  providers=work.same_provider, as_of=2026-12-08)
%expect(case=14 a repeated claim ID is refused, actual=&STAGE_PROBLEM.,
  expected=1 claim(s) repeat a claim_id)

/* Row 1 is fine: 120 is the highest age allowed. The region in row 3 has 50
   letters, but the last one is an accented n, which takes two bytes. */
data _null_;
  file "&TEST_DIR./range.csv";
  length region $ 51;
  region = cats(repeat('R', 48), 'C3B1'x);
  put 'Age,Gender,Date of Admission,Hospital,Billing Amount';
  put '120,Male,2026-12-08,Lee LLC,10';
  put '121,Male,2026-12-09,Lee LLC,10';
  put '-1,Male,2024-01-31,' region +(-1) ',10';
run;
%read_mapped_csv(client=client_b, path=&TEST_DIR./range.csv, out=work.range_source)
%stage_client(source=work.range_source, claims=work.range_claim, members=work.range_member,
  providers=work.range_provider, as_of=2026-12-08)
data _null_;
  length expected $ 300;
  expected = catx(' - ', 'region is over 50 bytes in 1 row(s) such as 3',
    'service_date is after the as-of date in 1 row(s) such as 2',
    'age is not 0 to 120 in 2 row(s) such as 2 3');
  call symputx('ALL_PROBLEMS', expected, 'G');
run;
%expect(case=15 impossible values and a region that would be cut are refused,
  actual=&STAGE_PROBLEM., expected=&ALL_PROBLEMS.)

/* IDs with letters in front, as client_c has. The second file mixes two kinds. */
data _null_;
  file "&TEST_DIR./letters.csv";
  put 'claim_id,member_id,dob,provider_id,in_network,smoker,paid_amount';
  put 'CLM51,BENE7,1980-01-15,PRV3,True,no,10';
  put 'CLM52,BENE8,1980-01-15,PRV3,True,no,20';
  file "&TEST_DIR./mixed.csv";
  put 'claim_id,member_id,dob,provider_id,in_network,smoker,paid_amount';
  put 'CLM51,BENE7,1980-01-15,PRV3,True,no,10';
  put 'CLM52,X7,1980-01-15,PRV3,True,no,20';
run;
%read_mapped_csv(client=ids, path=&TEST_DIR./letters.csv, out=work.letters_source)
%stage_client(source=work.letters_source, claims=work.letters_claim, members=work.letters_member,
  providers=work.letters_provider, as_of=2026-12-08)
proc sql noprint;
  select catx(' ', claim_id, member_id, provider_id) into :LETTERS separated by ' '
    from work.letters_claim order by claim_id;
quit;
%expect(case=16 letters in front of an ID are dropped, actual=&LETTERS.&STAGE_PROBLEM.,
  expected=51 7 3 52 8 3)
%read_mapped_csv(client=ids, path=&TEST_DIR./mixed.csv, out=work.mixed_source)
%stage_client(source=work.mixed_source, claims=work.mixed_claim, members=work.mixed_member,
  providers=work.mixed_provider, as_of=2026-12-08)
%expect(case=17 IDs that would become the same number are refused, actual=&STAGE_PROBLEM.,
  expected=member_id with different letters in front)

/* 12.5 must not become 125, and 16 digits are more than a number holds. */
data _null_;
  length raw $ 80 ids $ 200;
  do raw = 'BENE11001', '007', '12.5', '1E5', '-3', 'A01', '12 3', ' ', '1234567890123456';
    ids = catx(' ', ids, put(parse_id(raw), 16.));
  end;
  call symputx('PARSED_IDS', ids, 'G');
run;
%expect(case=22 only digits with letters in front are an ID, actual=&PARSED_IDS.,
  expected=11001 7 . . . . . . .)

/* Client two has its members in a second file, coded values, and NA for none. */
data _null_;
  file "&TEST_DIR./two_map.csv";
  put 'two,claims,claim,claim_id,';
  put 'two,claims,person,member_id,';
  put 'two,claims,code,diagnosis_code,';
  put 'two,claims,paid,paid_amount,';
  put 'two,members,person,member_id,';
  put 'two,members,sex,gender,';
  put 'two,members,state,region,';
  put 'two,members,flag_a,_CONDITION_,Cancer';
  put 'two,members,flag_b,_CONDITION_,Stroke';
  file "&TEST_DIR./two_claims.csv";
  put 'claim,person,code,paid';
  put '3,8,0389,30';
  put '1,7,NA,10';
  put '2,8,4019,20';
  file "&TEST_DIR./two_members.csv";
  put 'state,person,sex,flag_b,flag_a';
  put '39,7,1,Y,2';
  put '5,8,2,0,9';
run;
data work.column_map;
  infile "&TEST_DIR./two_map.csv" dsd truncover;
  if _n_ = 1 then do until(done);
    set work.column_map end=done;
    output;
  end;
  input client_id file_role source_column target_column default_value;
  output;
run;
data work.value_map;
  length client_id $ 32 target_column $ 32 source_value value_label $ 80;
  client_id = 'two';
  target_column = 'gender';
  source_value = '1';
  value_label = 'Male';
  output;
  source_value = '2';
  value_label = 'Female';
  output;
  target_column = 'region';
  source_value = '39';
  value_label = 'PA';
  output;
  target_column = '_CONDITION_';
  value_label = 'No';
  do source_value = '0', '2';
    output;
  end;
  source_value = 'Y';
  value_label = 'Yes';
  output;
run;
%read_mapped_csv(client=two, path=&TEST_DIR./two_claims.csv, out=work.two_claims, missing_text=NA,
  place=Inpatient)
%read_mapped_csv(client=two, role=members, path=&TEST_DIR./two_members.csv, out=work.two_members,
  missing_text=NA)
%join_member_file(claims=work.two_claims, members=work.two_members, out=work.two_source)
%apply_value_map(client=two, data=work.two_source)
proc sql noprint;
  select catx(' ', raw_claim_id, coalescec(raw_diagnosis_code, 'none'), raw_gender,
              raw_place_of_service)
    into :TWO_ROWS separated by ' '
    from work.two_source order by source_row;
quit;
%expect(case=18 members and labels are added and codes keep their zeros,
  actual=&JOIN_PROBLEM.&TWO_ROWS.,
  expected=3 0389 Female Inpatient 1 none Male Inpatient 2 4019 Female Inpatient)
%expect(case=19 a code without a label is reported, actual=&VALUE_PROBLEM.,
  expected=region has a code that config/value_map.csv does not list in 2 row(s))

data work.one_member;
  set work.two_members;
  where raw_member_id ne '7';
run;
%join_member_file(claims=work.two_claims, members=work.one_member, out=work.lost_source)
%expect(case=20 a claim without a member is refused, actual=&JOIN_PROBLEM.,
  expected=1 claim(s) have a member who is not in the members file)

%stage_conditions(client=two, members=work.two_members, out=work.two_conditions)
proc sql noprint;
  select catx(' ', member_id, condition) into :CONDITIONS separated by ' '
    from work.two_conditions;
quit;
%expect(case=21 a condition is listed for its members and an unknown code is reported,
  actual=&CONDITIONS. - &CONDITION_PROBLEM.,
  expected=7 Stroke - 1 condition value(s) are not Yes or No in config/value_map.csv)

/* Member 9 turns 61 a week after the as-of date, member 10 on it. Days / 365
   would make both 61. */
data _null_;
  file "&TEST_DIR./birthdays.csv";
  put 'claim_id,member_id,dob,provider_id,in_network,smoker,paid_amount';
  put '61,9,1965-12-15,3,True,no,10';
  put '62,10,1965-12-08,3,True,no,10';
run;
%read_mapped_csv(client=ids, path=&TEST_DIR./birthdays.csv, out=work.birthday_source)
%stage_client(source=work.birthday_source, claims=work.birthday_claim,
  members=work.birthday_member, providers=work.birthday_provider, as_of=2026-12-08)
proc sql noprint;
  select age into :BIRTHDAY_AGES separated by ' ' from work.birthday_member order by member_id;
quit;
%expect(case=23 a member is a year older on the birthday and not before,
  actual=&STAGE_PROBLEM.&BIRTHDAY_AGES., expected=60 61)
