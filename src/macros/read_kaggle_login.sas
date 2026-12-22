/*
Purpose: Turn kaggle.json into the Authorization header PROC HTTP sends.
Inputs:  file= path of kaggle.json: {"username":"...","key":"..."}.
Outputs: out= one-row dataset with AUTHORIZATION. The login stays in a
         dataset, never a macro variable, so the log cannot show it. Delete
         the dataset after use.
Usage:   %read_kaggle_login(file=&KAGGLE_LOGIN_FILE., out=work.kaggle_login)
*/
%macro read_kaggle_login(file=, out=);
  libname _kglogin json "&file.";
  data &out.(keep=authorization);
    length username key $ 200 login $ 401 authorization $ 700;
    set _kglogin.root;
    /* Newer tokens start with KGAT_ and are sent as they are. */
    if key =: 'KGAT_' then authorization = catx(' ', 'Bearer', key);
    else do;
      login = cats(username, ':', key);
      /* REMEMBER: STRIP first, or $BASE64X encodes the trailing blanks too. */
      authorization = catx(' ', 'Basic', put(strip(login), $base64x600.));
    end;
  run;
  libname _kglogin clear;
%mend read_kaggle_login;
