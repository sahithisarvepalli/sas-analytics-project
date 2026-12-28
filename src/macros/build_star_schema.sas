/*
Purpose: Turn the staged tables into a star schema: one fact table with a row
         per claim, and a dimension each for member, provider and date.
Inputs:  claims=, members=, providers= datasets from stage_client.sas, with
         one or more clients in them; as_of= run date, YYYY-MM-DD.
Outputs: WORK.FACT_CLAIMS, DIM_MEMBER, DIM_PROVIDER and DIM_DATE. DIM_DATE
         runs from 2010-01-01, or the first year with a claim if that is
         earlier, to one year after the run date.
Usage:   %build_star_schema(claims=staging.claim, members=staging.member,
                            providers=staging.provider, as_of=&RUN_DATE.)
         Then check the tables with check_star_schema.sas.
*/
%macro build_star_schema(claims=, members=, providers=, as_of=);
  %local first_date;
  %make_age_band_format()

  /* Two clients can use the same ID, so CLIENT_ID is part of each key. */
  proc sql noprint;
    create table work.dim_member as
      select client_id, member_id, dob, gender, region,
             put(age, age_band.) as age_band length=5
      from &members.;
    create table work.dim_provider as
      select client_id, provider_id, specialty, in_network, provider_region as region
      from &providers.;
    create table work.fact_claims as
      select client_id, claim_id, member_id, provider_id, service_date as date_key,
             billed_amount, allowed_amount, paid_amount,
             diagnosis_code, procedure_code, place_of_service
      from &claims.;
    select min(service_date) format=8. into :first_date trimmed from &claims.;
  quit;

  /* REMEMBER: INTNX with 'same' keeps the day and month, and turns 29 February
     into 28 February when the next year has no 29th. */
  data work.dim_date;
    length date_key year month_num 8 month_name $ 9 quarter 8 day_of_week $ 9;
    format date_key yymmdd10.;
    do date_key = min('01JAN2010'd, intnx('year', &first_date., 0))
        to intnx('year', input("&as_of.", yymmdd10.), 1, 'same');
      year = year(date_key);
      month_num = month(date_key);
      month_name = strip(put(date_key, monname9.));
      quarter = qtr(date_key);
      day_of_week = strip(put(date_key, downame9.));
      output;
    end;
  run;
%mend build_star_schema;
