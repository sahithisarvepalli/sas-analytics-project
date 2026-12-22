/*
Purpose: Copy one file out of a zip, byte for byte.
Inputs:  zip= zip file; member= file name, matched without its folder;
         out= file to write.
Outputs: The file. Global EXTRACT_OK: 1 when the member was found.
Usage:   %extract_from_zip(zip=/path/a.zip, member=insurance.csv, out=/path/insurance.csv)
*/
%macro extract_from_zip(zip=, member=, out=);
  %global EXTRACT_OK;
  %local found;
  %let EXTRACT_OK = 0;
  %let found =;

  filename _xzip zip "&zip.";
  data _null_;
    length name $ 500;
    folder = dopen('_xzip');
    if folder > 0 then do;
      do i = 1 to dnum(folder);
        name = dread(folder, i);
        if scan(name, -1, '/') = "&member." then do;
          call symputx('found', name, 'L');
          leave;
        end;
      end;
      folder = dclose(folder);
    end;
  run;
  filename _xzip clear;
  %if %length(&found.) = 0 %then %return;

  filename _xin zip "&zip." member="&found.";
  filename _xout "&out.";
  /* Fixed 256-byte reads; LENGTH= gives the size of the last, shorter one. */
  data _null_;
    infile _xin recfm=f lrecl=256 length=bytes eof=done unbuf;
    file _xout recfm=n;
    input;
    put _infile_ $varying256. bytes;
    return;
    done: stop;
  run;
  filename _xin clear;
  filename _xout clear;
  %let EXTRACT_OK = 1;
%mend extract_from_zip;
