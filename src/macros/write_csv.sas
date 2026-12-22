/*
Purpose: Write one client's rows of a table to a CSV, always the same way, so
         an unchanged result gives an unchanged file.
Inputs:  data= library.table with CLIENT_ID; client= client_id to keep;
         path= file to write.
Outputs: The CSV, without CLIENT_ID: a header, formatted values, empty fields
         for missing values, quotes where a value has a comma, LF line ends.
Usage:   %write_csv(data=kpi.kpis, client=client_a, path=/path/kpis.csv)
*/
%macro write_csv(data=, client=, path=);
  %local i n_columns header;
  proc sql noprint;
    select name into :header separated by ','
      from dictionary.columns
      where libname = "%upcase(%scan(&data., 1, .))"
        and memname = "%upcase(%scan(&data., 2, .))"
        and upcase(name) ne 'CLIENT_ID'
      order by varnum;
  quit;
  %let n_columns = &sqlobs.;

  data _null_;
    set &data.;
    where client_id = "&client.";
    file "&path." lrecl=32767 termstr=lf;
    length _line $ 32767 _field $ 500;
    if _n_ = 1 then put "%superq(header)";
    /* REMEMBER: VVALUE returns the value as its format shows it, for numbers
       and text alike. PROC EXPORT would cut decimals of an unformatted one. */
    %do i = 1 %to &n_columns.;
      if missing(%scan(%superq(header), &i., %str(,))) then _field = ' ';
      else _field = strip(vvalue(%scan(%superq(header), &i., %str(,))));
      if indexc(_field, ',"') > 0 then _field = quote(strip(_field));
      %if &i. = 1 %then _line = _field;
      %else _line = cats(_line, ',', _field);
      ;
    %end;
    _length = lengthn(_line);
    put _line $varying32767. _length;
  run;
%mend write_csv;
