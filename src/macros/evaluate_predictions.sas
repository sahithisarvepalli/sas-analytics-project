/*
Purpose: Score a yes or no prediction against what happened.
Inputs:  data= dataset with HIGH_COST (1 or 0) and P_1, the predicted chance
         of 1. Neither may be missing, and both classes must be present.
Outputs: out= one row: ACCURACY_PCT, SENSITIVITY_PCT (high-cost members
         found), SPECIFICITY_PCT (other members left alone) and AUC.
Usage:   %evaluate_predictions(data=work.scored, out=work.evaluation)
*/
%macro evaluate_predictions(data=, out=);
  /* REMEMBER: AUC is the chance that a random high-cost member ranks above a
     random other member: 0.5 is guessing, 1 is perfect. Ties count half, so
     the ranks need TIES=MEAN. */
  proc rank data=&data. out=work._ranked ties=mean;
    var p_1;
    ranks p_rank;
  run;
  proc sql;
    create table &out. as
      select 100 * mean((p_1 >= 0.5) = high_cost) as accuracy_pct format=12.2,
             100 * sum(p_1 >= 0.5 and high_cost = 1) / sum(high_cost = 1)
               as sensitivity_pct format=12.2,
             100 * sum(p_1 < 0.5 and high_cost = 0) / sum(high_cost = 0)
               as specificity_pct format=12.2,
             (sum(p_rank * high_cost) - sum(high_cost = 1) * (sum(high_cost = 1) + 1) / 2)
               / (sum(high_cost = 1) * sum(high_cost = 0)) as auc format=12.4
      from work._ranked;
  quit;
  proc datasets library=work nolist nowarn;
    delete _ranked;
  quit;
%mend evaluate_predictions;
