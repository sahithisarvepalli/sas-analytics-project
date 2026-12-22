/*
Purpose: Check that a CSV has the columns and row count we expect, before
         anything is calculated from it.
Inputs:  path= CSV file; columns= required names split by |; rows= expected
         data rows (blank: not checked).
Outputs: Globals CSV_ROWS, CSV_SHA256 and CSV_PROBLEM (blank when all is well).
Usage:   %check_csv_file(path=/path/insurance.csv, columns=age|sex, rows=1338)
         HASHING_FILE needs SAS 9.4M6 or later.
*/
%macro check_csv_file(path=, columns=, rows=);
  %global CSV_ROWS CSV_SHA256 CSV_PROBLEM;
  %local missing;
  %let CSV_ROWS = 0;
  %let CSV_SHA256 =;
  %let CSV_PROBLEM =;
  %let missing =;

  data _null_;
    infile "&path." lrecl=32767 end=last;
    length header $ 32767 wanted $ 100 missing $ 1000;
    input;
    if _n_ = 1 then do;
      header = compress(_infile_, '0D'x);
      /* A UTF-8 file may start with a byte order mark. */
      if header =: 'EFBBBF'x then header = substr(header, 4);
      do i = 1 to countw("&columns.", '|');
        wanted = scan("&columns.", i, '|');
        found = 0;
        do j = 1 to countw(header, ',', 'mq');
          if dequote(strip(scan(header, j, ',', 'mq'))) = wanted then found = 1;
        end;
        if not found then missing = catx(' and ', missing, wanted);
      end;
      call symputx('missing', missing, 'L');
    end;
    else if compress(_infile_, '0D'x) ne ' ' then data_rows + 1;
    if last then do;
      call symputx('CSV_ROWS', data_rows, 'G');
      call symputx('CSV_SHA256', lowcase(hashing_file('sha256', "&path.")), 'G');
    end;
  run;

  %if %length(&missing.) > 0 %then %let CSV_PROBLEM = missing column(s) &missing.;
  %else %if &CSV_ROWS. = 0 %then %let CSV_PROBLEM = no data rows;
  %else %if %length(&rows.) > 0 %then %do;
    %if &CSV_ROWS. ne &rows. %then
      %let CSV_PROBLEM = &CSV_ROWS. rows where config/datasets.csv expects &rows.;
  %end;
%mend check_csv_file;
