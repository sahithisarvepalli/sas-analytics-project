/*
Purpose: Turn one client's text columns into typed claim, member and provider
         tables. Amounts are rounded to cents per row and a missing birth
         date is derived from the age.
Inputs:  source= dataset from read_mapped_csv.sas; as_of= run date,
         YYYY-MM-DD.
Outputs: claims=, members= and providers= datasets. Global STAGE_PROBLEM:
         every rule that a row breaks, or blank when every row is usable.
Usage:   %stage_client(source=work.source, claims=work.claim,
                       members=work.member, providers=work.provider,
                       as_of=&RUN_DATE.)
*/
/* REMEMBER: never write run_date=&RUN_DATE. as a parameter default. Names are
   not case-sensitive, so the parameter refers to itself and becomes blank. */
%macro stage_client(source=, claims=, members=, providers=, as_of=);
  %global STAGE_PROBLEM;
  %local as_of_date n_rules;
  %if %length(&as_of.) = 0 %then %do;
    %let STAGE_PROBLEM = as_of is blank;
    %return;
  %end;
  %let STAGE_PROBLEM = no claim rows;
  %let as_of_date = %sysfunc(inputn(&as_of., yymmdd10.));
  /* REMEMBER: a _TEMPORARY_ array cannot use {*}, so its size must be given. */
  %let n_rules = 12;

  data &claims.(keep=client_id claim_id member_id provider_id service_date diagnosis_code
                     procedure_code billed_amount allowed_amount paid_amount place_of_service)
       work._stage_members(keep=client_id claim_id member_id dob age gender region smoker
                                effective_date)
       work._stage_providers(keep=client_id claim_id provider_id specialty in_network
                                  provider_region);
    set &source. end=last;
    length claim_id member_id provider_id service_date 8 diagnosis_code procedure_code $ 8
           billed_amount allowed_amount paid_amount 8 place_of_service $ 20
           dob age 8 gender $ 10 region $ 50 smoker $ 7 effective_date 8
           specialty $ 80 in_network 8 provider_region $ 50
           problems $ 2000;
    /* The log is public, so a problem names the rule and the first three rows,
       never the value. */
    array rule{&n_rules.} $ 40 _temporary_ (
      'member_id is not a number' 'provider_id is not a number'
      'service_date is not YYYY-MM-DD' 'paid_amount is not a number'
      'billed_amount is not a number' 'allowed_amount is not a number'
      'age is not a number' 'dob is not YYYY-MM-DD' 'in_network is not yes or no'
      'diagnosis_code is over 8 characters' 'procedure_code is over 8 characters'
      'smoker is not yes or no');
    array is_bad{&n_rules.} _temporary_;
    array n_bad{&n_rules.} _temporary_ (&n_rules. * 0);
    array bad_rows{&n_rules.} $ 40 _temporary_;
    format service_date dob effective_date yymmdd10. billed_amount allowed_amount paid_amount 14.2;

    /* REMEMBER: ?? keeps a bad value from writing "Invalid data" notes, so
       the checks below can report it in plain words instead. */
    claim_id = source_row;
    member_id = input(raw_member_id, ?? 32.);
    provider_id = input(raw_provider_id, ?? 32.);
    service_date = input(raw_service_date, ?? yymmdd10.);
    effective_date = input(raw_effective_date, ?? yymmdd10.);

    /* REMEMBER: ROUND(x, 0.01) rounds halves away from zero; ROUNDE
       rounds them to the even digit. Each row is rounded before any total,
       or the totals differ by cents. */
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
    select (upcase(raw_smoker));
      when ('TRUE', 'T', 'YES', 'Y', '1') smoker = 'Yes';
      when ('FALSE', 'F', 'NO', 'N', '0') smoker = 'No';
      when (' ') smoker = 'Unknown';
      otherwise smoker = ' ';
    end;

    /* Codes are never cut. Descriptions are cut to their column width. */
    diagnosis_code = raw_diagnosis_code;
    procedure_code = raw_procedure_code;
    place_of_service = raw_place_of_service;
    gender = raw_gender;
    region = raw_region;
    specialty = raw_specialty;
    provider_region = raw_provider_region;

    is_bad{1} = (member_id = .);
    is_bad{2} = (provider_id = .);
    is_bad{3} = (service_date = .);
    is_bad{4} = (paid_amount = .);
    is_bad{5} = (billed_amount = .);
    is_bad{6} = (allowed_amount = .);
    is_bad{7} = (raw_age ne ' ' and age = .);
    is_bad{8} = (raw_dob ne ' ' and dob = .);
    is_bad{9} = (in_network = .);
    is_bad{10} = (lengthn(raw_diagnosis_code) > 8);
    is_bad{11} = (lengthn(raw_procedure_code) > 8);
    is_bad{12} = (smoker = ' ');
    do i = 1 to dim(is_bad);
      if is_bad{i} then do;
        n_bad{i} = n_bad{i} + 1;
        if n_bad{i} <= 3 then bad_rows{i} = catx(' ', bad_rows{i}, source_row);
      end;
    end;

    /* REMEMBER: whole days / 365, not YRDIF. It drifts from the birthday by
       the leap days, but it matches a birth date derived from an age above. */
    if dob ne . then age = floor((&as_of_date. - dob) / 365);

    if last then do;
      do i = 1 to dim(is_bad);
        if n_bad{i} > 0 then problems = catx(' - ', problems,
          catx(' ', rule{i}, 'in', n_bad{i}, 'row(s) such as', bad_rows{i}));
      end;
      call symputx('STAGE_PROBLEM', problems, 'G');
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
