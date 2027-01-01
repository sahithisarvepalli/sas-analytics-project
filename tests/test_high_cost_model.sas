/*
Purpose: Test the high-cost model where it can go wrong: the percentile, the
         split, the scores, repeat runs and data that cannot be modelled.
Inputs:  src/macros/, through pipeline_config.sas. Makes its own members.
Outputs: One "NOTE: [test_high_cost_model] PASS" line per case, or an ERROR
         line with FAIL.
Usage:   %save_log(tests/test_high_cost_model) in ondemand/save_logs.sas.
*/
%include "%sysget(PROJECT_ROOT)/src/pipeline/pipeline_config.sas";
%let TEST_NAME = test_high_cost_model;

data work.t_values;
  do amount = 3, ., 1, 4, 2;
    output;
  end;
run;
%quantile_linear(data=work.t_values, var=amount, p=0.9)
%expect(case=1 a percentile between two values is interpolated, actual=&QUANTILE., expected=3.7)
data work.t_one;
  amount = 4;
run;
%quantile_linear(data=work.t_one, var=amount, p=0.9)
%expect(case=2 the percentile of one value is that value, actual=&QUANTILE., expected=4)

/* Four pairs of a high-cost and another member: 3 ranked right and 1 tie. */
data work.t_scored;
  high_cost = 1;
  do p_1 = 0.9, 0.4;
    output;
  end;
  high_cost = 0;
  do p_1 = 0.4, 0.1;
    output;
  end;
run;
%evaluate_predictions(data=work.t_scored, out=work.t_scores)
proc sql noprint;
  select catx(' ', accuracy_pct, sensitivity_pct, specificity_pct, auc) into :SCORES trimmed
    from work.t_scores;
quit;
%expect(case=3 scores match the ones worked out by hand, actual=&SCORES., expected=75 50 100 0.875)

/* 1,000 members whose cost rises with age. Everyone is in network, nobody
   has a smoking status, and one member is alone in a region. */
data work.t_members;
  length member_region $ 50 smoker $ 7;
  call streaminit(1);
  in_network = 1;
  smoker = 'Unknown';
  claims = 1;
  do member_id = 1 to 1000;
    age = 20 + mod(member_id, 50);
    if member_id = 1 then member_region = 'Alone';
    else if mod(member_id, 3) = 0 then member_region = 'East';
    else member_region = 'West';
    paid_total = 1000 * age + 30000 * rand('uniform');
    output;
  end;
run;

%macro read_evaluation(name);
  %global &name.;
  proc sql noprint;
    select catx(' ', train_members, test_members, accuracy_pct, sensitivity_pct,
                specificity_pct, auc) into :&name. trimmed
      from work.t_evaluation;
  quit;
%mend read_evaluation;

%fit_high_cost_model(data=work.t_members, out=work.t_evaluation)
%read_evaluation(FIRST_RUN)
proc sql noprint;
  select catx(' ', train_members, test_members, auc > 0.8) into :FOUND trimmed
    from work.t_evaluation;
quit;
%expect(case=4 the model is tested on the held-back fifth and finds the pattern,
  actual=&MODEL_PROBLEM.&FOUND., expected=800 200 1)
%expect(case=5 a column with one value is left out, actual=&MODEL_PREDICTORS.,
  expected=age member_region)

/* The same members in another order must give the same scores. */
proc sort data=work.t_members;
  by descending paid_total;
run;
%fit_high_cost_model(data=work.t_members, out=work.t_evaluation)
%read_evaluation(SECOND_RUN)
%expect(case=6 a second run gives the same scores, actual=&SECOND_RUN., expected=&FIRST_RUN.)

data work.t_small;
  set work.t_members(obs=500);
run;
%fit_high_cost_model(data=work.t_small, out=work.t_evaluation)
proc sql noprint;
  select catx(' ', claims, nmiss(accuracy_pct, auc)) into :SKIPPED trimmed
    from work.t_evaluation;
quit;
%expect(case=7 too few high-cost members gives no scores, actual=&SKIPPED. &MODEL_PROBLEM.,
  expected=500 2 only 50 high-cost members and the model needs 55)

/* 55 of 550 members are high-cost, but the 11 held back cost far less than the
   44 in training, so the training cut-off leaves none to test on. The split
   depends only on SEED=, the order and the size of each class. */
data work.t_floor;
  set work.t_members(drop=paid_total);
  where member_id <= 550;
  high_cost = (member_id <= 55);
run;
proc sort data=work.t_floor;
  by high_cost member_id;
run;
proc surveyselect data=work.t_floor out=work.t_floor_split method=srs samprate=0.2 seed=42
                  outall noprint;
  strata high_cost;
run;
data work.t_floor(drop=high_cost selected);
  set work.t_floor_split(keep=member_id member_region smoker in_network claims age high_cost selected);
  if high_cost = 0 then paid_total = member_id;
  else if selected = 1 then paid_total = 1000 + member_id;
  else paid_total = 1000000 + member_id;
run;
%fit_high_cost_model(data=work.t_floor, out=work.t_evaluation)
proc sql noprint;
  select catx(' ', claims, nmiss(sensitivity_pct, auc)) into :SKIPPED trimmed
    from work.t_evaluation;
quit;
%expect(case=8 too few high-cost test members gives no scores, actual=&SKIPPED. &MODEL_PROBLEM.,
  expected=550 2 only 0 high-cost members to test on and the scores need 11)

/* Only smoking changes the cost here. The costs of the two groups overlap,
   or the model could not be estimated. */
data work.t_smokers;
  set work.t_members;
  if _n_ = 1 then call streaminit(2);
  if rand('bernoulli', 0.2) then smoker = 'Yes';
  else smoker = 'No';
  paid_total = 20000 * (smoker = 'Yes') + rand('normal', 50000, 10000);
run;
%fit_high_cost_model(data=work.t_smokers, out=work.t_evaluation)
proc sql noprint;
  select auc > 0.65 into :FOUND trimmed from work.t_evaluation;
quit;
%expect(case=9 smoking is used and predicts the cost,
  actual=&MODEL_PROBLEM.&FOUND. &MODEL_PREDICTORS., expected=1 age member_region smoker)

/* The cost depends only on a condition, which is not a class column. */
data work.t_conditions;
  set work.t_members;
  if _n_ = 1 then call streaminit(3);
  has_condition1 = rand('bernoulli', 0.2);
  has_condition2 = 0;
  paid_total = 20000 * has_condition1 + rand('normal', 50000, 10000);
run;
%fit_high_cost_model(data=work.t_conditions, out=work.t_evaluation,
  flags=has_condition1 has_condition2)
proc sql noprint;
  select auc > 0.65 into :FOUND trimmed from work.t_evaluation;
quit;
%expect(case=10 a condition is used and one that nobody has is left out,
  actual=&MODEL_PROBLEM.&FOUND. &MODEL_PREDICTORS., expected=1 age member_region has_condition1)

/* Member 2 has no condition, and client b has other ones. */
data work.t_base;
  do member_id = 1 to 3;
    output;
  end;
run;
data work.t_condition;
  length client_id $ 32 member_id 8 condition $ 50;
  client_id = 'a';
  member_id = 1;
  do condition = 'Stroke', 'Cancer';
    output;
  end;
  member_id = 3;
  condition = 'Stroke';
  output;
  client_id = 'b';
  member_id = 2;
  condition = 'Diabetes';
  output;
run;
%add_condition_flags(data=work.t_base, conditions=work.t_condition, client=a, out=work.t_flagged)
proc sql noprint;
  select catx(' ', member_id, has_condition1, has_condition2) into :FLAGS separated by ' / '
    from work.t_flagged order by member_id;
quit;
%expect(case=11 a member without a condition gets zeros, actual=&CONDITION_FLAGS. - &FLAGS.,
  expected=has_condition1 has_condition2 - 1 1 1 / 2 0 0 / 3 0 1)
