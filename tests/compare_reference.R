# Run from the extracted repository root. Only the demo cluster is used.
# Save an independent, sorted list of cohort rows for parity testing.
if (.Platform$OS.type == "windows" && !l10n_info()[["UTF-8"]]) {
  invisible(Sys.setlocale("LC_CTYPE", ".UTF-8"))
}
# Keep regenerated outputs separate from the checked-in reference.
out <- file.path(normalizePath("results", winslash="/", mustWork=TRUE), "r_check")
dir.create(out, showWarnings=FALSE)
work <- tempfile("survey-r-")
stopifnot(dir.create(work))
sources <- file.path("survey2evidence/study", c("config", "sql", "tests", "R", "run.R"))
stopifnot(all(file.copy(sources, work, recursive=TRUE)))
setwd(work)
source("run.R")
execute <- dbRun
dbRun <- function(script) {
  j <- match("COMMIT;",script)
  if(is.na(j) || !any(grepl("CREATE TABLE pilot.portable_cohort",script,fixed=TRUE))) return(execute(script))
  extra <- c("\\echo @@cohort_records",
    "COPY (SELECT * FROM pilot.portable_cohort ORDER BY 1,2,3,4) TO STDOUT WITH (FORMAT CSV, HEADER);")
  raw <- execute(append(script,extra,after=j-1))
  marker <- match("@@cohort_records",raw)
  stopifnot(!is.na(marker),marker<length(raw))
  writeLines(raw[(marker+1):length(raw)],file.path(out,"r_synthetic_cohort.csv"))
  raw[seq_len(marker-1)]
}
demo <- runStudy("check")
files <- list.files(demo, pattern="[.]csv$", full.names=TRUE)
stopifnot(length(files)==13L, all(file.copy(files, out, overwrite=TRUE)))
message("Regenerated the R reference in ", out)
