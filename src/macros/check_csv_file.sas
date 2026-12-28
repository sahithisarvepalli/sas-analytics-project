/*
Purpose: Check that a CSV is the file we expect, before anything is calculated
         from it.
Inputs:  path= CSV file; columns= required names split by |; rows= expected
         data rows; sha256= hash of the pinned file. A blank one is not
         checked.
Outputs: Globals CSV_ROWS, CSV_SHA256 and CSV_PROBLEM (blank when all is well).
Usage:   %check_csv_file(path=/path/insurance.csv, columns=age|sex, rows=1338)
         HASHING_FILE needs SAS 9.4M6 or later.
*/
%macro check_csv_file(path=, columns=, rows=, sha256=);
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
      call missing(wanted, missing);
      %if %length(&columns.) > 0 %then %do;
        do i = 1 to countw("&columns.", '|');
          wanted = scan("&columns.", i, '|');
          found = 0;
          do j = 1 to countw(header, ',', 'mq');
            if dequote(strip(scan(header, j, ',', 'mq'))) = wanted then found = 1;
          end;
          if not found then missing = catx(' and ', missing, wanted);
        end;
      %end;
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
      %let CSV_PROBLEM = &CSV_ROWS. rows where config/source_files.csv expects &rows.;
  %end;
  /* Same shape but other values: only the hash can tell. */
  %if %length(&CSV_PROBLEM.) = 0 and %length(&sha256.) > 0 %then %do;
    %if "&CSV_SHA256." ne "&sha256." %then
      %let CSV_PROBLEM = SHA-256 differs from config/source_files.csv;
  %end;
%mend check_csv_file;
