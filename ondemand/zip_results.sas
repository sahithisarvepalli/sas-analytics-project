/*
Purpose: Pack everything under results/ into one zip in your SAS OnDemand home
         folder, so you download one file. Files under data/ are never packed.
         Steps: docs/setup-sas-ondemand.md.
Inputs:  The repo in REPO_DIR (put there by get_repo.sas), with logs written
         by save_logs.sas.
Outputs: ~/sas-analytics-results.zip. Each file keeps its folder inside the zip, so
         unzipping it at the top of your clone puts it back under results/.
Usage:   Submit after save_logs.sas. Download sas-analytics-results.zip from your
         home folder (right click, Download), then in your clone run
           unzip -o ~/Downloads/sas-analytics-results.zip
         and commit the logs with the programs they belong to.
*/
%let REPO_DIR = %sysget(HOME)/sas-analytics-project;
%let ZIP_DIR = %sysget(HOME);

/* Add every file under one folder (relative to REPO_DIR), walking subfolders.
   A name without a dot is treated as a folder; one that will not open is
   skipped with a NOTE. .gitkeep placeholders are left out. */
%macro zip_results_folder(folder, depth);
  %local fref rc did j n name;
  %let fref = zr&depth.;
  %let rc = %sysfunc(filename(fref, &REPO_DIR./&folder.));
  %let did = %sysfunc(dopen(&fref.));
  %if &did. = 0 %then %do;
    %put NOTE: [zip_results] Skipped &folder.: not a folder.;
    %let rc = %sysfunc(filename(fref));
    %return;
  %end;
  %let n = %sysfunc(dnum(&did.));
  %do j = 1 %to &n.;
    %let name = %sysfunc(dread(&did., &j.));
    %if %index(&name., .) = 0 %then
      %zip_results_folder(&folder./&name., %eval(&depth. + 1));
    %else %if &name. ne .gitkeep %then %do;
      ods package(results) add file="&REPO_DIR./&folder./&name." path="&folder./";
      %let count = %eval(&count. + 1);
    %end;
  %end;
  %let rc = %sysfunc(dclose(&did.));
  %let rc = %sysfunc(filename(fref));
%mend zip_results_folder;

%macro zip_results(folder=results);
  %local count;
  %let count = 0;
  ods package(results) open nopf;
  %zip_results_folder(&folder., 0)
  ods package(results) publish archive
    properties(archive_name="sas-analytics-results.zip" archive_path="&ZIP_DIR.");
  ods package(results) close;
  %put NOTE: [zip_results] DONE. &count. file(s) in &ZIP_DIR./sas-analytics-results.zip.;
%mend zip_results;

%zip_results()
