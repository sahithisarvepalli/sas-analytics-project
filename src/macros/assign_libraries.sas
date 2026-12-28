/*
Purpose: Assign the libraries of the pipeline in one place, so moving the data
         means changing one file.
Inputs:  root= folder of the repo.
Outputs: Libraries STAGING, DW and KPI, each in a folder of that name in
         data/processed/, which is created when it is missing.
Usage:   %assign_libraries(root=&PROJECT_ROOT.)
*/
%macro assign_libraries(root=);
  %local i name;
  %do i = 1 %to 3;
    %let name = %scan(staging dw kpi, &i.);
    %make_folders(root=&root., path=data/processed/&name.)
    libname &name. "&root./data/processed/&name.";
  %end;
%mend assign_libraries;
