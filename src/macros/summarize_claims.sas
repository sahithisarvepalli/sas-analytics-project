/*
Purpose: Summarize staged claims into the KPI tables, one set of rows per
         client.
Inputs:  claims=, members=, providers= datasets from stage_client.sas, with
         one or more clients in them.
Outputs: In WORK: KPIS, MONTHLY, LOSS_RATIO, NETWORK_SUMMARY and
         DIAGNOSIS_SUMMARY, then the chart tables DASH_HEADLINE,
         DASH_MONTHLY, DASH_REGION_NETWORK and DASH_LOSS_RATIO_REGION.
         Global KPI_PROBLEM (blank when every table adds up to the claims).
Usage:   %summarize_claims(claims=staging.claim, members=staging.member,
                           providers=staging.provider)
*/
%macro summarize_claims(claims=, members=, providers=);
  %global KPI_PROBLEM;
  %local i tables n_clients n_matched;
  %let KPI_PROBLEM =;

  /* REMEMBER: 18<-30 means above 18, up to 30. An age of 0 is outside the
     first band, so it gets a blank band. */
  proc format;
    value age_band 0<-18 = '0-18'
                   18<-30 = '19-30'
                   30<-45 = '31-45'
                   45<-60 = '46-60'
                   60<-200 = '60+'
                   other = ' ';
  run;

  proc sql;
    create table work._claims as
      select c.client_id, c.claim_id, m.region as member_region,
             case when p.in_network = 1 then 'True' else 'False' end as in_network length=5,
             put(m.age, age_band.) as age_band length=5,
             intnx('month', c.service_date, 0) as month format=yymmdd10.,
             c.diagnosis_code, c.billed_amount, c.allowed_amount, c.paid_amount
      from &claims. as c
        inner join &members. as m
          on c.client_id = m.client_id and c.member_id = m.member_id
        inner join &providers. as p
          on c.client_id = p.client_id and c.provider_id = p.provider_id;

    create table work.kpis as
      select client_id, age_band, member_region, in_network,
             count(*) as claims format=12.,
             round(sum(paid_amount), 0.01) as paid_total format=20.2,
             round(mean(paid_amount), 0.000001) as paid_avg format=20.6
      from work._claims
      group by client_id, age_band, member_region, in_network
      order by client_id, age_band, member_region, in_network;

    create table work.monthly as
      select client_id, month, member_region, in_network,
             count(*) as claims format=12.,
             round(sum(paid_amount), 0.01) as paid_total format=20.2
      from work._claims
      group by client_id, month, member_region, in_network
      order by client_id, month, member_region, in_network;

    /* REMEMBER: a ratio of sums, not a mean of each claim's ratio, or a small
       claim would count as much as a large one. */
    create table work.loss_ratio as
      select client_id, member_region, in_network,
             count(*) as claims format=12.,
             round(sum(billed_amount), 0.01) as billed_total format=20.2,
             round(sum(allowed_amount), 0.01) as allowed_total format=20.2,
             round(sum(paid_amount), 0.01) as paid_total format=20.2,
             case when sum(billed_amount) > 0
               then round(sum(paid_amount) / sum(billed_amount) * 100, 0.01)
               else . end as loss_ratio_pct format=12.2,
             case when sum(billed_amount) > 0
               then round(sum(allowed_amount) / sum(billed_amount) * 100, 0.01)
               else . end as allowed_ratio_pct format=12.2
      from work._claims
      group by client_id, member_region, in_network
      order by client_id, member_region, in_network;

    create table work.dash_headline as
      select client_id,
             count(*) as claims format=12.,
             round(sum(paid_amount), 0.01) as paid_total format=20.2,
             round(mean(paid_amount), 0.000001) as paid_avg format=20.6
      from work._claims
      group by client_id
      order by client_id;

    create table work._network as
      select client_id, in_network,
             count(*) as claims format=12.,
             round(sum(paid_amount), 0.01) as paid_total format=20.2,
             round(mean(paid_amount), 0.000001) as paid_avg format=20.6
      from work._claims
      group by client_id, in_network;
    create table work.network_summary as
      select n.client_id, n.in_network, n.claims, n.paid_total, n.paid_avg,
             round(n.claims / h.claims * 100, 0.01) as utilization_pct format=12.2
      from work._network as n
        inner join work.dash_headline as h on n.client_id = h.client_id
      order by n.client_id, n.in_network;

    /* Position 4 is paid_total: highest first, then by code. */
    create table work.diagnosis_summary as
      select client_id, diagnosis_code,
             count(*) as claims format=12.,
             round(sum(paid_amount), 0.01) as paid_total format=20.2,
             round(mean(paid_amount), 0.000001) as paid_avg format=20.6,
             round(sum(billed_amount), 0.01) as billed_total format=20.2
      from work._claims
      group by client_id, diagnosis_code
      order by 1, 4 desc, 2;

    create table work.dash_monthly as
      select client_id, month,
             count(*) as claims format=12.,
             round(sum(paid_amount), 0.01) as paid_total format=20.2
      from work._claims
      group by client_id, month
      order by client_id, month;

    /* Position 5 is paid_total. */
    create table work._regions as
      select client_id, member_region,
             round(sum(billed_amount), 0.01) as billed_total format=20.2,
             round(sum(allowed_amount), 0.01) as allowed_total format=20.2,
             round(sum(paid_amount), 0.01) as paid_total format=20.2,
             case when sum(billed_amount) > 0
               then round(sum(paid_amount) / sum(billed_amount) * 100, 0.01)
               else . end as loss_ratio_pct format=12.2
      from work._claims
      group by client_id, member_region
      order by 1, 5 desc, 2;
  quit;

  /* The charts show the 10 regions with the highest paid total. */
  data work.dash_loss_ratio_region;
    set work._regions;
    by client_id;
    if first.client_id then region_rank = 0;
    region_rank + 1;
    if region_rank <= 10;
    drop region_rank;
  run;

  %let tables = kpis monthly loss_ratio network_summary diagnosis_summary;
  proc sql noprint;
    create table work.dash_region_network as
      select l.client_id, l.member_region, l.in_network, l.claims, l.paid_total
      from work.loss_ratio as l
        inner join work.dash_loss_ratio_region as r
          on l.client_id = r.client_id and l.member_region = r.member_region
      order by l.client_id, l.member_region, l.in_network;

    /* A claim that lost its member or provider in the join, or was counted
       twice, shows up here. */
    create table work._expected as
      select client_id, count(*) as claims, sum(paid_amount) as paid_total
      from &claims.
      group by client_id;
    create table work._totals as
      %do i = 1 %to %sysfunc(countw(&tables.));
        %if &i. > 1 %then union all;
        select client_id, sum(claims) as claims, sum(paid_total) as paid_total
          from work.%scan(&tables., &i.)
          group by client_id
      %end;
      ;
    select count(*) into :n_clients trimmed from work._expected;
    select count(*) into :n_matched trimmed
      from work._totals as t
        inner join work._expected as e on t.client_id = e.client_id
      where t.claims = e.claims and abs(t.paid_total - e.paid_total) < 0.005;
  quit;
  %if &n_matched. ne %eval(&n_clients. * %sysfunc(countw(&tables.))) %then
    %let KPI_PROBLEM = the KPI tables do not add up to the claims;

  proc datasets library=work nolist nowarn;
    delete _claims _network _regions _expected _totals;
  quit;
%mend summarize_claims;
