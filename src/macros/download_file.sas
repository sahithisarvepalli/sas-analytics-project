/*
Purpose: Download one HTTPS address to a file, following redirects by hand so
         the login goes only to the first server.
Inputs:  url= address; out= file to write; login= optional dataset with
         AUTHORIZATION (see read_kaggle_login.sas).
Outputs: The file. Globals DOWNLOAD_HTTP_STATUS (0 when there was no answer)
         and DOWNLOAD_IS_ZIP (1 when the answer is 200 and a zip file).
Usage:   %download_file(url=https://example.com/a.zip, out=/path/a.zip)
         Needs SAS 9.4M5 or later (NOFOLLOWLOC and the status variable).
*/
%macro download_file(url=, out=, login=);
  %global DOWNLOAD_HTTP_STATUS DOWNLOAD_IS_ZIP;
  %local hop redirected saved_quotelenmax;
  %let DOWNLOAD_HTTP_STATUS = 0;
  %let DOWNLOAD_IS_ZIP = 0;
  %let saved_quotelenmax = %sysfunc(getoption(quotelenmax));
  /* Signed storage addresses are longer than 262 characters. */
  options noquotelenmax;

  filename _dlout "&out.";
  filename _dlhead temp;
  filename _dlcode temp;

  data work._dl_request;
    length url $ 8000 authorization $ 700;
    url = symget('url');
    authorization = ' ';
    %if %length(&login.) > 0 %then %do;
      set &login.;
    %end;
  run;

  %do hop = 1 %to 5;
    /* TIMEOUT= is in seconds. Without it a server that stops answering holds the
       session. A timeout is an ERROR, so it still fails the run. */
    /* REMEMBER: an address with & in it breaks as a macro variable (&X looks
       like another variable). Write the step to a file with the address in
       single quotes and include it; NOSOURCE2 keeps it out of the log. */
    data _null_;
      set work._dl_request;
      file _dlcode lrecl=32767;
      length quoted $ 8200;
      quoted = quote(strip(url), "'");
      put 'proc http method="GET" out=_dlout headerout=_dlhead nofollowloc timeout=300 url='
        quoted ';';
      if authorization ne ' ' then do;
        quoted = quote(strip(authorization), "'");
        put 'headers "Authorization"=' quoted ';';
      end;
      put 'run;';
    run;
    %include _dlcode / nosource2 lrecl=32767;

    %let DOWNLOAD_HTTP_STATUS = 0;
    %if &syserr. <= 4 and %symexist(SYS_PROCHTTP_STATUS_CODE) %then
      %let DOWNLOAD_HTTP_STATUS = &SYS_PROCHTTP_STATUS_CODE.;
    %let redirected = 0;
    %if %index(%str( 301 302 303 307 308 ), %str( &DOWNLOAD_HTTP_STATUS. )) > 0 %then %do;
      data work._dl_request(keep=url authorization);
        length url $ 8000 authorization $ 700 line $ 8200;
        infile _dlhead lrecl=32767 truncover;
        input line $char8200.;
        line = compress(line, '0D'x);
        if upcase(line) =: 'LOCATION:' then do;
          url = strip(substr(line, 10));
          if url =: '/' then url = cats('https://www.kaggle.com', url);
          authorization = ' ';
          output;
          call symputx('redirected', 1, 'L');
          stop;
        end;
      run;
    %end;
    %if &redirected. = 0 %then %goto finish;
  %end;

  %finish:
  /* A login page also answers 200, so look at the file: a zip starts PK. */
  %if &DOWNLOAD_HTTP_STATUS. = 200 %then %do;
    data _null_;
      infile _dlout recfm=n;
      input signature $char2.;
      if signature = 'PK' then call symputx('DOWNLOAD_IS_ZIP', 1, 'G');
      stop;
    run;
  %end;

  filename _dlcode clear;
  filename _dlhead clear;
  filename _dlout clear;
  proc datasets library=work nolist nowarn;
    delete _dl_request;
  quit;
  options &saved_quotelenmax.;
%mend download_file;
