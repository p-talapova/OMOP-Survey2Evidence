# Called only inside a private synthetic demo database.
siteChecks <- function(folder) {
  stopifnot(Sys.getenv("PGUSER")=="sqdemo",Sys.getenv("PGHOST")=="127.0.0.1")
  keys <- c("SQ_CDM_SCHEMA","SQ_VOCAB_SCHEMA","SQ_INPUT_SCHEMA","SQ_STUDY_SCHEMA","SQ_PROFILES","SQ_CLINICAL")
  old <- Sys.getenv(keys,unset=NA_character_,names=TRUE)
  on.exit({Sys.unsetenv(keys); if(any(!is.na(old))) do.call(Sys.setenv,as.list(old[!is.na(old)]))})
  Sys.setenv(SQ_CDM_SCHEMA="synthetic",SQ_VOCAB_SCHEMA="synthetic",SQ_INPUT_SCHEMA="intake",SQ_CLINICAL="no")
  checks <- character()
  check <- function(label,ok) {
    if (!isTRUE(ok)) stop("Site check failed. ",label)
    checks <<- c(checks,label)
  }
  expectError <- function(pattern) {
    msg <- tryCatch({runStudy("site");""},error=function(e) conditionMessage(e))
    grepl(pattern,msg,fixed=TRUE,useBytes=TRUE)
  }
  audit <- sqlText("sql/answer_audit.sql",list(voc="synthetic"))
  rows <- dbRun(c("CREATE TABLE pilot.review AS",audit,
    "COPY (SELECT source_code,question_count FROM pilot.review ORDER BY source_code) TO STDOUT WITH CSV;"))
  check("reuse across two test questions",length(rows)==3L && all(endsWith(rows,",2")))
  for (p in c("t1dx","phq9","asthma","items")) {
    Sys.setenv(SQ_STUDY_SCHEMA=paste0("test_",p),SQ_PROFILES=p)
    dir <- runStudy("site")
    cnt <- read.csv(file.path(dir,"counts.csv"))
    check(paste(p,"profile alone"),nrow(cnt)==3L && cnt$persons[1]==12)
    if (p=="phq9") {
      audit <- read.csv(file.path(dir,"audit.csv"))
      check("strict domain catches three Measurement rows",sum(audit$n[audit$category=="domain_mismatch"])==3)
    }
  }
  Sys.setenv(SQ_PROFILES="t1dx",SQ_STUDY_SCHEMA="test_broken")
  dbRun("UPDATE synthetic.observation SET person_id=5 WHERE observation_id=21;")
  check("person mismatch stops run",expectError("another person"))
  dbRun("UPDATE synthetic.observation SET person_id=1 WHERE observation_id=21; UPDATE synthetic.concept_relationship SET invalid_reason='D' WHERE concept_id_1=2100000111;")
  check("broken T1DX path stops run",expectError("T1DX expected"))
  dbRun("UPDATE synthetic.concept_relationship SET invalid_reason=NULL;")
  dir <- runStudy("site")
  check("rollback leaves schema available",file.exists(file.path(dir,"metrics.csv")))
  check("existing schema is protected",expectError("already exists"))
  Sys.setenv(SQ_STUDY_SCHEMA="test_invalid;")
  check("invalid identifier rejected",expectError("lowercase"))
  write.csv(data.frame(test=checks,passed=TRUE),file.path(folder,"site_checks.csv"),row.names=FALSE)
  message(length(checks)," site-path checks passed")
}
