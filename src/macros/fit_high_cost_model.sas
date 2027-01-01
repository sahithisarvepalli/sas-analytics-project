/*
Purpose: Predict which members are in the top 10% by paid total, from age,
         region, network, smoking and chronic conditions, and test it on
         members the model has not seen. The top 10% is worked out on the
         training members.
Inputs:  data= one row per member of one client: MEMBER_ID, AGE,
         MEMBER_REGION, IN_NETWORK, SMOKER, CLAIMS, PAID_TOTAL. Members
         without an age are left out. flags= more columns to predict from, each
         1 or 0, or blank.
Outputs: out= one row for model_evaluation.csv. Globals MODEL_PREDICTORS, the
         columns used, and MODEL_PROBLEM: why there is no model, or blank.
         Without a model the scores in the row are missing.
Usage:   %fit_high_cost_model(data=work.members, out=work.evaluation)
*/
%macro fit_high_cost_model(data=, out=, flags=);
  %global MODEL_PROBLEM MODEL_PREDICTORS;
  %local n_high n_flags i column columns n_values class_columns classes n_unscored;
  %let MODEL_PREDICTORS =;
  %let n_flags = 0;
  %if %length(&flags.) > 0 %then %let n_flags = %sysfunc(countw(&flags.));
  %let MODEL_PROBLEM = no member has an age;
  proc sql;
    create table &out. as
      select sum(claims) as claims format=12., . as train_members format=12.,
             . as test_members format=12., . as accuracy_pct format=12.2,
             . as sensitivity_pct format=12.2, . as specificity_pct format=12.2,
             . as auc format=12.4
      from &data.;
  quit;

  data work._members;
    set &data.;
    where age is not missing;
  run;
  %quantile_linear(data=work._members, var=paid_total, p=0.9)
  %if %length(&QUANTILE.) = 0 %then %return;
  data work._members;
    set work._members;
    high_cost = (paid_total > &QUANTILE.);
  run;
  proc sql noprint;
    select sum(high_cost) into :n_high trimmed from work._members;
  quit;
  /* 20% of 55 is 11: scores of a smaller group could describe a person. */
  %if &n_high. < 55 %then %do;
    %let MODEL_PROBLEM = only &n_high. high-cost members and the model needs 55;
    %return;
  %end;

  /* Hold back 20% of each class for the test. */
  /* REMEMBER: SEED= repeats the split only if the rows come in the same order,
     so sort by a unique key first. */
  proc sort data=work._members;
    by high_cost member_id;
  run;
  proc surveyselect data=work._members out=work._split method=srs samprate=0.2 seed=42
                    outall noprint;
    strata high_cost;
  run;
  /* The split is stratified on the cut-off over all members, so both parts get
     their share of high-cost members. The labels use the training members'
     cut-off, so test members do not set their own labels. */
  data work._train_paid;
    set work._split(keep=paid_total selected);
    where selected = 0;
  run;
  %quantile_linear(data=work._train_paid, var=paid_total, p=0.9)
  data work._split;
    set work._split;
    high_cost = (paid_total > &QUANTILE.);
  run;
  /* The training cut-off can be above the one that sized the split, so count
     the high-cost test members again. */
  proc sql noprint;
    select sum(high_cost) into :n_high trimmed from work._split where selected = 1;
  quit;
  %if &n_high. < 11 %then %do;
    %let MODEL_PROBLEM = only &n_high. high-cost members to test on and the scores need 11;
    %return;
  %end;

  /* A region needs 100 training members, about 10 of them high-cost. Smaller
     ones share the group Other, because client_b has far more hospitals than a
     model can estimate. If Other is too small as well, it joins the largest
     region. */
  proc sql;
    create table work._regions as
      select member_region, count(*) as n_members
      from work._split
      where selected = 0
      group by member_region;
    create table work._grouped as
      select s.member_id, s.age, s.in_network, s.smoker, s.high_cost, s.selected,
             %do i = 1 %to &n_flags.; s.%scan(&flags., &i.), %end;
             case when r.n_members >= 100 then s.member_region
                  when (select sum(n_members) from work._regions where n_members < 100) >= 100
                    then 'Other'
                  else (select min(member_region) from work._regions
                          where n_members = (select max(n_members) from work._regions))
             end as member_region length=50
      from work._split as s
        left join work._regions as r on s.member_region = r.member_region
      order by s.high_cost, s.member_id;
    /* Only 10% are high-cost. Weights make both classes count the same. */
    create table work._class_sizes as
      select high_cost, count(*) as n_class
      from work._grouped
      where selected = 0
      group by high_cost;
    create table work._train as
      select g.*, 1 / c.n_class as class_weight
      from work._grouped as g
        inner join work._class_sizes as c on g.high_cost = c.high_cost
      where g.selected = 0
      order by g.high_cost, g.member_id;
  quit;

  /* A column with one value cannot explain anything. */
  %let classes =;
  %let class_columns = member_region in_network smoker;
  %let columns = age &class_columns. &flags.;
  %do i = 1 %to %sysfunc(countw(&columns.));
    %let column = %scan(&columns., &i.);
    proc sql noprint;
      select count(distinct &column.) into :n_values trimmed from work._train;
    quit;
    %if &n_values. > 1 %then %do;
      %let MODEL_PREDICTORS = &MODEL_PREDICTORS. &column.;
      %if %sysfunc(findw(&class_columns., &column.)) > 0 %then
        %let classes = &classes. &column.;
    %end;
  %end;
  %if %length(&MODEL_PREDICTORS.) = 0 %then %do;
    %let MODEL_PROBLEM = every predictor has a single value;
    %return;
  %end;

  proc logistic data=work._train noprint;
    %if %length(&classes.) > 0 %then %do;
      class &classes. / param=ref;
    %end;
    model high_cost(event='1') = &MODEL_PREDICTORS.;
    weight class_weight / normalize;
    score data=work._grouped(where=(selected = 1)) out=work._scored;
  run;
  proc sql noprint;
    select count(*) into :n_unscored trimmed from work._scored where p_1 is missing;
  quit;
  %if &n_unscored. > 0 %then %do;
    %let MODEL_PROBLEM = &n_unscored. test members have a value the training part does not;
    %return;
  %end;

  %evaluate_predictions(data=work._scored, out=work._scores)
  proc sql;
    create table &out. as
      select (select sum(claims) from &data.) as claims format=12.,
             (select count(*) from work._train) as train_members format=12.,
             (select count(*) from work._scored) as test_members format=12.,
             s.accuracy_pct, s.sensitivity_pct, s.specificity_pct, s.auc
      from work._scores as s;
  quit;
  %let MODEL_PROBLEM =;
  proc datasets library=work nolist nowarn;
    delete _members _split _train_paid _regions _grouped _class_sizes _train _scored _scores;
  quit;
%mend fit_high_cost_model;
