/*
Purpose: Turn one client's text columns into typed claim, member and provider
         tables. Amounts are rounded to cents per row and a missing birth
         date is derived from the age. An ID such as CLM123 becomes 123.
Inputs:  source= dataset from read_mapped_csv.sas; as_of= the date to
         work out ages on, YYYY-MM-DD.
Outputs: claims=, members= and providers= datasets. Global STAGE_PROBLEM:
         every rule that a row breaks, or blank when every row is usable.
         Global STAGE_CHECKS: counts of what is allowed but worth a look, as
         repeated_rows= negative_paid= member_conflicts= provider_conflicts=.
Usage:   %stage_client(source=work.source, claims=work.claim,
                       members=work.member, providers=work.provider,
                       as_of=&RUN_DATE.)
*/
/* REMEMBER: never write run_date=&RUN_DATE. as a parameter default. Names are
   not case-sensitive, so the parameter refers to itself and becomes blank. */
%macro stage_client(source=, claims=, members=, providers=, as_of=);
  %global STAGE_PROBLEM STAGE_CHECKS;
  %local as_of_date n_rules n_repeated_ids repeated_rows negative_paid member_conflicts
         provider_conflicts;
  %let STAGE_CHECKS =;
  %if %length(&as_of.) = 0 %then %do;
    %let STAGE_PROBLEM = as_of is blank;
    %return;
  %end;
  %let as_of_date = %sysfunc(inputn(&as_of., yymmdd10.));
  %if &as_of_date. = . %then %do;
    %let STAGE_PROBLEM = as_of is not a date;
    %return;
  %end;
  %let STAGE_PROBLEM = no claim rows;
  /* REMEMBER: a _TEMPORARY_ array cannot use {*}, so its size must be given. */
  %let n_rules = 17;

  data &claims.(keep=client_id claim_id member_id provider_id service_date diagnosis_code
                     procedure_code billed_amount allowed_amount paid_amount place_of_service)
       work._stage_members(keep=client_id claim_id member_id dob age gender region smoker)
       work._stage_providers(keep=client_id claim_id provider_id specialty in_network
                                  provider_region);
    set &source. end=last;
    length claim_id member_id provider_id service_date 8 diagnosis_code procedure_code $ 8
           billed_amount allowed_amount paid_amount 8 place_of_service $ 20
           dob age 8 gender $ 10 region $ 50 smoker $ 7
           specialty $ 80 in_network 8 provider_region $ 50
           problems $ 2000 prefix $ 20;
    /* The log is public, so a problem names the rule and the first three rows,
       never the value. */
    array rule{&n_rules.} $ 40 _temporary_ (
      'member_id is not a number' 'provider_id is not a number'
      'service_date is not YYYY-MM-DD' 'paid_amount is not a number'
      'billed_amount is not a number' 'allowed_amount is not a number'
      'age is not a number' 'dob is not YYYY-MM-DD' 'in_network is not yes or no'
      'diagnosis_code is over 8 characters' 'procedure_code is over 8 characters'
      'smoker is not yes or no' 'claim_id is not a number' 'region is over 50 characters'
      'service_date is after the as-of date' 'age is not 0 to 120'
      'an ID has other letters in front');
    array is_bad{&n_rules.} _temporary_;
    array n_bad{&n_rules.} _temporary_ (&n_rules. * 0);
    array bad_rows{&n_rules.} $ 40 _temporary_;
    array raw_id{3} raw_claim_id raw_member_id raw_provider_id;
    array id{3} claim_id member_id provider_id;
    array first_prefix{3} $ 20 _temporary_;
    format service_date dob yymmdd10. billed_amount allowed_amount paid_amount 14.2;

    /* REMEMBER: ?? keeps a bad value from writing "Invalid data" notes, so
       the checks below can report it in plain words instead. */
    /* Letters in front of an ID are dropped only when every row has the same
       ones, so two IDs cannot become the same number. */
    is_bad{17} = 0;
    do i = 1 to dim(id);
      prefix = ' ';
      if prxmatch('/^[A-Za-z]+[1-9]\d*\s*$/', raw_id{i}) then do;
        prefix = compress(raw_id{i}, , 'd');
        id{i} = input(compress(raw_id{i}, , 'kd'), ?? 32.);
      end;
      else id{i} = input(raw_id{i}, ?? 32.);
      if _n_ = 1 then first_prefix{i} = prefix;
      if id{i} ne . and prefix ne first_prefix{i} then is_bad{17} = 1;
    end;
    service_date = input(raw_service_date, ?? yymmdd10.);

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

    /* Codes and regions are never cut, because the reports group by them. Other
       descriptions are cut to their column width. */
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
    is_bad{13} = (claim_id = .);
    is_bad{14} = (lengthn(raw_region) > 50);
    is_bad{15} = (service_date > &as_of_date.);

    /* REMEMBER: whole days / 365, not YRDIF. It drifts from the birthday by
       the leap days, but it matches a birth date derived from an age above. */
    if dob ne . then age = floor((&as_of_date. - dob) / 365);
    /* A birth date after the as-of date gives an age below 0. */
    is_bad{16} = (age ne . and not (0 <= age <= 120));

    do i = 1 to dim(is_bad);
      if is_bad{i} then do;
        n_bad{i} = n_bad{i} + 1;
        if n_bad{i} <= 3 then bad_rows{i} = catx(' ', bad_rows{i}, source_row);
      end;
    end;

    if last then do;
      do i = 1 to dim(is_bad);
        if n_bad{i} > 0 then problems = catx(' - ', problems,
          catx(' ', rule{i}, 'in', n_bad{i}, 'row(s) such as', bad_rows{i}));
      end;
      call symputx('STAGE_PROBLEM', problems, 'G');
    end;
  run;

  /* A repeated row can be a claim sent twice or two claims that look the same.
     Without a claim ID nobody can tell, so it is counted, not removed. A repeated
     claim ID is always wrong. */
  /* REMEMBER: COUNT(DISTINCT x) leaves out missing values, so a blank next to a
     value is not a conflict. */
  proc sql noprint;
    select count(*) - count(distinct claim_id) into :n_repeated_ids trimmed from &claims.;
    select count(*) - count(distinct row_sha256) into :repeated_rows trimmed from &source.;
    select count(*) into :negative_paid trimmed from &claims.
      where paid_amount is not missing and paid_amount < 0;
    select count(*) into :member_conflicts trimmed
      from (select member_id from work._stage_members
              group by member_id
              having count(distinct dob) > 1 or count(distinct gender) > 1
                  or count(distinct region) > 1 or count(distinct smoker) > 1);
    select count(*) into :provider_conflicts trimmed
      from (select provider_id from work._stage_providers
              group by provider_id
              having count(distinct specialty) > 1 or count(distinct in_network) > 1
                  or count(distinct provider_region) > 1);
  quit;
  %let STAGE_CHECKS = repeated_rows=&repeated_rows. negative_paid=&negative_paid.;
  %let STAGE_CHECKS = &STAGE_CHECKS. member_conflicts=&member_conflicts.;
  %let STAGE_CHECKS = &STAGE_CHECKS. provider_conflicts=&provider_conflicts.;
  %if %length(&STAGE_PROBLEM.) = 0 and &n_repeated_ids. > 0 %then
    %let STAGE_PROBLEM = &n_repeated_ids. claim(s) repeat a claim_id;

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
