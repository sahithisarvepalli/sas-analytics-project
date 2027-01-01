/*
Purpose: Test the KPI tables where they can go wrong: band edges, ratios,
         shares per client, blanks, commas in names, lost claims, small
         groups.
Inputs:  src/macros/, through pipeline_config.sas. Makes its own claims.
Outputs: One "NOTE: [test_kpi_tables] PASS" line per case, or an ERROR line
         with FAIL.
Usage:   %save_log(tests/test_kpi_tables) in ondemand/save_logs.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";
%let TEST_NAME = test_kpi_tables;
%let TEST_DIR = %sysfunc(pathname(work));

/* Clients a and b share IDs. Provider 2 is out of network. */
%make_age_band_format()
data _null_;
  file "&TEST_DIR./member.csv";
  put 'a,1,18,East';
  put 'a,2,19,East';
  put 'a,3,0,East';
  put 'a,4,60,"Smith, Jones"';
  put 'a,5,61,"Smith, Jones"';
  put 'b,1,30,West';
run;
data work.t_member;
  infile "&TEST_DIR./member.csv" dsd truncover;
  length client_id $ 32 member_id age 8 region $ 50 age_band $ 5;
  input client_id member_id age region;
  age_band = put(age, age_band.);
run;
data _null_;
  file "&TEST_DIR./provider.csv";
  put 'a,1,1';
  put 'a,2,0';
  put 'b,1,1';
run;
data work.t_provider;
  infile "&TEST_DIR./provider.csv" dsd truncover;
  length client_id $ 32 provider_id in_network 8;
  input client_id provider_id in_network;
run;
data _null_;
  file "&TEST_DIR./claim.csv";
  put 'a,1,1,1,2023-01-31,I10,100,80,50';
  put 'a,2,2,1,2023-02-01,I10,300,200,60';
  put 'a,3,3,2,2023-02-28,E11,0,0,10.5';
  put 'a,4,4,1,2023-02-10,E11,0,0,-5';
  put 'a,5,5,1,2023-02-10,E11,0,0,20';
  put 'b,1,1,1,2023-01-01,Z00,0,0,1000';
run;
data work.t_claim;
  infile "&TEST_DIR./claim.csv" dsd truncover;
  length client_id $ 32 claim_id member_id provider_id date_key 8 diagnosis_code $ 8
         billed_amount allowed_amount paid_amount 8;
  informat date_key yymmdd10.;
  place_of_service = 'Office';
  input client_id claim_id member_id provider_id date_key diagnosis_code
        billed_amount allowed_amount paid_amount;
run;
%summarize_claims(claims=work.t_claim, members=work.t_member, providers=work.t_provider)
%expect(case=1 tables that add up have no problem, actual=&KPI_PROBLEM., expected=)

/* Read by paid amount: ages 60 0 61 18 19. */
proc sql noprint;
  select case when age_band = ' ' then 'blank' else age_band end, paid_total
    into :BANDS separated by ' ', :IGNORED separated by ' '
    from work.kpis where client_id = 'a' order by paid_total;
  select catx(' ', in_network, put(paid_to_billed_pct, 8.2)) into :RATIOS separated by ' '
    from work.paid_to_billed where client_id = 'a' and member_region = 'East';
  select catx(' ', client_id, in_network, put(utilization_pct, 8.2)) into :SHARES separated by ' '
    from work.network_summary;
  select catx(' ', put(month, yymmdd10.), claims) into :MONTHS separated by ' '
    from work.dash_monthly where client_id = 'a';
quit;
%expect(case=2 band edges belong to the lower band and age 0 is in the first, actual=&BANDS.,
        expected=46-60 0-18 61+ 0-18 19-30)
%expect(case=3 paid-to-billed is a ratio of sums and missing without billing, actual=&RATIOS.,
        expected=False . True 27.50)
%expect(case=4 network shares add up per client, actual=&SHARES.,
        expected=a False 20.00 a True 80.00 b True 100.00)
%expect(case=5 days are grouped by calendar month, actual=&MONTHS.,
        expected=2023-01-01 1 2023-02-01 4)

/* A bar stands in for the comma and # for the quote, which %expect cannot take. */
%write_csv(data=work.paid_to_billed, client=a, path=&TEST_DIR./paid_to_billed.csv)
data _null_;
  infile "&TEST_DIR./paid_to_billed.csv" truncover;
  input line $char200.;
  if _n_ = 4 then call symputx('CSV_LINE', translate(line, '|#', ',"'));
run;
%expect(case=6 a CSV quotes commas and leaves missing values empty, actual=&CSV_LINE.,
        expected=#Smith| Jones#|True|2|2|0.00|0.00|15.00||)

/* Eleven regions paid 1 to 11, and a claim whose member does not exist. */
data work.t_claim work.t_member(keep=client_id member_id age_band region)
     work.t_provider(keep=client_id provider_id in_network);
  length client_id $ 32 region $ 50 diagnosis_code $ 8 place_of_service $ 20;
  client_id = 'c';
  place_of_service = 'Office';
  provider_id = 1;
  in_network = 1;
  output work.t_provider;
  date_key = '01JAN2023'd;
  diagnosis_code = 'Z00';
  billed_amount = 0;
  allowed_amount = 0;
  age_band = '31-45';
  do member_id = 1 to 12;
    claim_id = member_id;
    paid_amount = member_id;
    region = cats('R', member_id);
    output work.t_claim;
    if member_id <= 11 then output work.t_member;
  end;
run;
%summarize_claims(claims=work.t_claim, members=work.t_member, providers=work.t_provider)
proc sql noprint;
  select catx(' ', count(*), min(paid_total)) into :TOP_REGIONS trimmed
    from work.dash_region_network;
quit;
%expect(case=7 only the ten regions with the highest paid total are kept, actual=&TOP_REGIONS.,
        expected=10 2)
%expect(case=8 a claim without a member is reported, actual=&KPI_PROBLEM.,
        expected=the KPI tables do not add up to the claims)

/* South is too small. North alone would then be the total minus the rest, so it
   goes too. Inside East the same happens to both networks. */
data _null_;
  file "&TEST_DIR./groups.csv";
  put 'a,West,True,30';
  put 'a,West,False,15';
  put 'a,East,True,20';
  put 'a,East,False,4';
  put 'a,North,True,11';
  put 'a,South,True,10';
  put 'b,South,True,50';
run;
data work.t_groups;
  infile "&TEST_DIR./groups.csv" dsd truncover;
  length client_id $ 32 member_region $ 50 in_network $ 5 claims 8;
  input client_id member_region in_network claims;
  members = claims;
run;
%hide_small_groups(data=work.t_groups, client=a, by=member_region in_network,
  order_by=descending claims, out=work.t_visible)
proc sql noprint;
  select catx(' ', member_region, in_network, claims) into :VISIBLE separated by ' '
    from work.t_visible;
quit;
%expect(case=9 a small group is hidden and cannot be worked out from the total,
  actual=&VISIBLE. hidden &HIDDEN_ROWS., expected=West True 30 West False 15 hidden 4)

/* One member has all 12 claims of code B, so code B is too small. */
data work.t_repeat;
  length client_id $ 32 diagnosis_code $ 8 claims members 8;
  client_id = 'a';
  do diagnosis_code = 'A', 'B', 'C', 'D';
    claims = 40;
    members = 30;
    if diagnosis_code = 'B' then do;
      claims = 12;
      members = 1;
    end;
    if diagnosis_code = 'C' then members = 11;
    output;
  end;
run;
%hide_small_groups(data=work.t_repeat, client=a, by=diagnosis_code, out=work.t_visible)
proc sql noprint;
  select diagnosis_code into :VISIBLE separated by ' ' from work.t_visible;
  select count(*) into :MEMBER_COLUMNS trimmed from dictionary.columns
    where libname = 'WORK' and memname = 'T_VISIBLE' and upcase(name) = 'MEMBERS';
quit;
%expect(case=10 many claims of one member are a small group, actual=&VISIBLE. &MEMBER_COLUMNS.,
  expected=A D 0)

/* Member 1 has two claims and two conditions. Member 3 has no claim, and client
   b has no conditions. */
data work.t_claim;
  length client_id $ 32 member_id paid_amount 8;
  client_id = 'a';
  member_id = 1;
  do paid_amount = 10, 30;
    output;
  end;
  member_id = 2;
  paid_amount = 20;
  output;
  client_id = 'b';
  output;
run;
data work.t_condition;
  length client_id $ 32 member_id 8 condition $ 50;
  client_id = 'a';
  member_id = 1;
  do condition = 'Cancer', 'Stroke';
    output;
  end;
  do member_id = 2 to 3;
    output;
  end;
run;
%summarize_conditions(claims=work.t_claim, conditions=work.t_condition)
proc sql noprint;
  select catx(' ', client_id, condition, claims, members, member_avg)
    into :CONDITIONS separated by ' / '
    from work.condition_summary;
quit;
%expect(case=11 cost per condition counts members and not claims, actual=&CONDITIONS.,
  expected=a Cancer 2 1 40 / a All members 3 2 30 / a Stroke 3 2 30)
