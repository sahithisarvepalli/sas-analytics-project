/*
Purpose: Turn one client's text columns into typed claim, member and provider
         tables. The rules below are written in SAS; they follow
         insurance-analytics-project, so the totals can be compared.
Inputs:  source= dataset from read_mapped_csv.sas; as_of= run date,
         YYYY-MM-DD.
Outputs: claims=, members= and providers= datasets. Global STAGE_PROBLEM
         (blank when every row is usable).
Usage:   %stage_client(source=work.source, claims=work.claim,
                       members=work.member, providers=work.provider,
                       as_of=&RUN_DATE.)
*/
/* REMEMBER: never write run_date=&RUN_DATE. as a parameter default. Names are
   not case-sensitive, so the parameter refers to itself and becomes blank. */
%macro stage_client(source=, claims=, members=, providers=, as_of=);
  %global STAGE_PROBLEM;
  %local as_of_date;
  %if %length(&as_of.) = 0 %then %do;
    %let STAGE_PROBLEM = as_of is blank;
    %return;
  %end;
  %let STAGE_PROBLEM = no claim rows;
  %let as_of_date = %sysfunc(inputn(&as_of., yymmdd10.));

  data &claims.(keep=client_id claim_id member_id provider_id service_date diagnosis_code
                     procedure_code billed_amount allowed_amount paid_amount place_of_service)
       work._stage_members(keep=client_id claim_id member_id dob age gender region effective_date)
       work._stage_providers(keep=client_id claim_id provider_id specialty in_network
                                  provider_region);
    set &source. end=last;
    length claim_id member_id provider_id service_date 8 diagnosis_code procedure_code $ 8
           billed_amount allowed_amount paid_amount 8 place_of_service $ 20
           dob age 8 gender $ 10 region $ 50 effective_date 8
           specialty $ 80 in_network 8 provider_region $ 50
           problem first_problem $ 200;
    retain first_problem ' ' bad_rows 0;
    format service_date dob effective_date yymmdd10. billed_amount allowed_amount paid_amount 14.2;

    /* REMEMBER: ?? keeps a bad value from writing "Invalid data" notes, so
       the checks below can report it in plain words instead. */
    claim_id = source_row;
    member_id = input(raw_member_id, ?? 32.);
    provider_id = input(raw_provider_id, ?? 32.);
    service_date = input(raw_service_date, ?? yymmdd10.);
    effective_date = input(raw_effective_date, ?? yymmdd10.);

    /* REMEMBER: ROUND(x, 0.01) rounds halves away from zero, like the
       NUMERIC(12,2) columns of the Python project. Each row is rounded before
       any total, or the totals differ by cents. */
    billed_amount = input(raw_billed_amount, ?? 32.);
    allowed_amount = input(raw_allowed_amount, ?? 32.);
    paid_amount = input(raw_paid_amount, ?? 32.);
    if billed_amount ne . then billed_amount = round(billed_amount, 0.01);
    if allowed_amount ne . then allowed_amount = round(allowed_amount, 0.01);
    if paid_amount ne . then paid_amount = round(paid_amount, 0.01);

    /* Without a birth date, count back from the age: 365.25 days a year. */
    age = input(raw_age, ?? 32.);
    if raw_dob ne ' ' then dob = input(raw_dob, ?? yymmdd10.);
    else if age ne . then dob = floor(&as_of_date. - age * 365.25);

    select (upcase(raw_in_network));
      when ('TRUE', 'T', 'YES', 'Y', '1') in_network = 1;
      when ('FALSE', 'F', 'NO', 'N', '0') in_network = 0;
      otherwise in_network = .;
    end;

    /* Codes are never cut. Descriptions are cut to their column width. */
    diagnosis_code = raw_diagnosis_code;
    procedure_code = raw_procedure_code;
    place_of_service = raw_place_of_service;
    gender = raw_gender;
    region = raw_region;
    specialty = raw_specialty;
    provider_region = raw_provider_region;

    if member_id = . then problem = 'member_id is not a number';
    else if provider_id = . then problem = 'provider_id is not a number';
    else if service_date = . then problem = 'service_date is not YYYY-MM-DD';
    else if paid_amount = . then problem = 'paid_amount is not a number';
    else if billed_amount = . then problem = 'billed_amount is not a number';
    else if allowed_amount = . then problem = 'allowed_amount is not a number';
    else if raw_age ne ' ' and age = . then problem = 'age is not a number';
    else if raw_dob ne ' ' and dob = . then problem = 'dob is not YYYY-MM-DD';
    else if in_network = . then problem = 'in_network is not yes or no';
    else if lengthn(raw_diagnosis_code) > 8 then problem = 'diagnosis_code is over 8 characters';
    else if lengthn(raw_procedure_code) > 8 then problem = 'procedure_code is over 8 characters';
    else problem = ' ';
    if problem ne ' ' then do;
      bad_rows + 1;
      if first_problem = ' ' then first_problem = catx(' ', 'row', source_row, problem);
    end;

    /* REMEMBER: whole days / 365, not YRDIF. It drifts from the birthday by
       the leap days, but the Python project counts age this way. */
    if dob ne . then age = floor((&as_of_date. - dob) / 365);

    if last then do;
      if bad_rows = 0 then call symputx('STAGE_PROBLEM', ' ', 'G');
      else call symputx('STAGE_PROBLEM',
        catx(' ', 'unusable rows:', bad_rows, 'of', _n_, 'and the first is', first_problem), 'G');
    end;
  run;

  /* One row per member and per provider: the first claim's values win. */
  proc sort data=work._stage_members;
    by member_id claim_id;
  run;
  data &members.;
    set work._stage_members;
    by member_id;
    if first.member_id;
    drop claim_id;
  run;
  proc sort data=work._stage_providers;
    by provider_id claim_id;
  run;
  data &providers.;
    set work._stage_providers;
    by provider_id;
    if first.provider_id;
    drop claim_id;
  run;

  proc datasets library=work nolist nowarn;
    delete _stage_members _stage_providers;
  quit;
%mend stage_client;
