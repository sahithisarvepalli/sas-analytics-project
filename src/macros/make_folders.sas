/*
Purpose: Create each missing folder of a path, like mkdir -p.
Inputs:  root= folder that exists; path= folders below it, split by /.
Outputs: The folders.
Usage:   %make_folders(root=&PROJECT_ROOT., path=data/raw/client_a)
*/
%macro make_folders(root=, path=);
  %local i segment parent rc;
  %let parent = &root.;
  %do i = 1 %to %sysfunc(countw(&path., /));
    %let segment = %scan(&path., &i., /);
    %if not %sysfunc(fileexist(&parent./&segment.)) %then
      %let rc = %sysfunc(dcreate(&segment., &parent.));
    %let parent = &parent./&segment.;
  %end;
%mend make_folders;
