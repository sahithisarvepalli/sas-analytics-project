/*
Purpose: Define the AGE_BAND. format, so every table uses the same bands.
Inputs:  None.
Outputs: Format AGE_BAND. in WORK.
Usage:   %make_age_band_format()
         put(age, age_band.) gives 0-18, 19-30, 31-45, 46-60 or 61+.
*/
/* REMEMBER: 18<-30 means above 18, up to 30. The first range has no <, so
   a newborn (age 0) is in 0-18 and not in a blank band. */
%macro make_age_band_format();
  proc format;
    value age_band 0-18 = '0-18'
                   18<-30 = '19-30'
                   30<-45 = '31-45'
                   45<-60 = '46-60'
                   60<-high = '61+'
                   other = ' ';
  run;
%mend make_age_band_format;
