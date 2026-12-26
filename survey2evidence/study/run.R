# Run from the project root. Default to the private synthetic demo.
source("R/demo_cluster.R")
source("R/Hades.R")
source("config/study.R")

fileText <- function(path) paste(readLines(path, warn=FALSE, encoding="UTF-8"),collapse="\n")
sqlText <- function(path, args) {
  s <- fileText(path)
  for (k in names(args)) s <- gsub(paste0("__",k,"__"),as.character(args[[k]]),s,fixed=TRUE)
  if (grepl("__[a-z0-9]+__",s)) stop("Unresolved template in ",path)
  s
}
dbRun <- function(script) {
  tmp <- tempfile(fileext=".sql")
  err <- tempfile()
  on.exit(unlink(c(tmp,err)),add=TRUE)
  writeLines(script,tmp,useBytes=TRUE)
  res <- suppressWarnings(system2(pgTool("psql"), c("-X","-q","-w","-v","ON_ERROR_STOP=1","-f",shQuote(tmp)),stdout=TRUE,stderr=err))
  if (!is.null(attr(res,"status"))) stop(paste(iconv(readLines(err,warn=FALSE),from="UTF-8",to="UTF-8",sub="?"),collapse="\n"),call.=FALSE)
  res
}
exportBlocks <- function(res, folder, tables) {
  if(!dir.exists(folder) && !dir.create(folder,recursive=TRUE)) stop("Output folder unavailable")
  marks <- which(startsWith(res,"@@"))
  stopifnot(identical(res[marks],paste0("@@",tables)))
  ends <- c(marks[-1],length(res)+1L)
  for (i in seq_along(tables)) {
    writeLines(res[(marks[i]+1L):(ends[i]-1L)],file.path(folder,paste0(tables[i],".csv")))
  }
}
getProfiles <- function(demo) {
  defs <- read.csv("config/cohorts.csv",stringsAsFactors=FALSE)
  p <- if(demo) unique(defs$profile) else unique(trimws(strsplit(Sys.getenv("SQ_PROFILES"),",",fixed=TRUE)[[1]]))
  if(!length(p) || !all(p %in% c("phq9","t1dx","asthma","items"))) stop("Set SQ_PROFILES to one or more of phq9,t1dx,asthma,items")
  includeClinical <- demo || (Sys.getenv("SQ_CLINICAL","no")=="yes" && "asthma" %in% p)
  defs[defs$profile %in% p & (includeClinical | !(defs$cohortId %in% 103:108)),]
}
hadesStep <- function(cdm,study,defs,demo=FALSE) {
  for (p in c("DatabaseConnector","SqlRender","CohortGenerator"))
    if (!requireNamespace(p,quietly=TRUE)) stop("Missing HADES dependency ",p,". See docs/HADES.md.")
  stopifnot(all(nzchar(Sys.getenv(c("PGHOST","PGUSER","PGDATABASE","PGPASSWORD","DATABASECONNECTOR_JAR_FOLDER")))))
  details <- DatabaseConnector::createConnectionDetails(dbms="postgresql",
    server=paste(Sys.getenv("PGHOST"),Sys.getenv("PGDATABASE"),sep="/"),
    port=Sys.getenv("PGPORT","5432"),user=Sys.getenv("PGUSER"),password=Sys.getenv("PGPASSWORD"),
    extraSettings=if(demo) "sslmode=disable" else "sslmode=verify-full")
  con <- DatabaseConnector::connect(details)
  on.exit(DatabaseConnector::disconnect(con),add=TRUE)
  h <- runHades(con,cdm,study,defs[,c("cohortId","cohortName")])
  print(h$counts)
  invisible(h)
}
runStudy <- function(mode="demo",cfg=studySettings) {
  stopifnot(mode %in% c("demo","site","hades","demo-hades","check"))
  demo <- mode %in% c("demo","demo-hades","check")
  defs <- getProfiles(demo)
  profiles <- unique(defs$profile)
  schema <- function(k,n=63L) .sqSchema(Sys.getenv(paste0("SQ_",k,"_SCHEMA")),n)
  cdm <- if (demo) "synthetic" else schema("CDM")
  out <- if (demo) "pilot" else schema("STUDY",57L)
  if (mode=="hades") return(hadesStep(cdm,out,defs))
  inp <- if (demo) "intake" else schema("INPUT")
  voc <- if (demo) cdm else .sqSchema(Sys.getenv("SQ_VOCAB_SCHEMA",cdm))
  if (out %in% c(inp,voc,cdm)) stop("Select a fresh study schema")
  if (!demo && !all(nzchar(Sys.getenv(c("PGHOST","PGDATABASE","PGUSER"))))) stop("Set explicit PostgreSQL connection variables.")
  nums <- unlist(cfg[c("baselineStart","baselineEnd","followStart","followTarget","followEnd","scoreThreshold")])
  stopifnot(is.numeric(nums),length(nums)==6,all(is.finite(nums)),all(nums==trunc(nums)),all(abs(nums)<10000),
    nums[1]<=nums[2],nums[2]<0,nums[3]>0,nums[3]<=nums[4],nums[4]<=nums[5],nums[6]>=0,nums[6]<=27)
  if(demo) cfg$allowOffDomainScore <- TRUE
  pars <- list(cdm=cdm,out=out,voc=voc,"in"=inp,profiles=paste0("'",profiles,"'",collapse=","),
    ids=paste(defs$cohortId,collapse=","),allow=if(isTRUE(cfg$allowOffDomainScore)) "true" else "false",
    b0=nums[1],b1=nums[2],f0=nums[3],ft=nums[4],f1=nums[5],threshold=nums[6])
  build <- function() {
    scripts <- c(if(demo) c("sql/contract.sql","tests/fixture.sql","tests/event_fixture.sql","tests/items_fixture.sql"),"sql/01_input.sql","sql/02_rules.sql","sql/03_scores.sql","sql/04_output.sql","sql/05_events.sql","sql/06_items.sql")
    pars$clinical <- if (103L %in% defs$cohortId) sqlText("sql/clinical.sql",pars) else ""
    core <- vapply(scripts,sqlText,character(1),args=pars,USE.NAMES=FALSE)
    tables <- c("metrics","counts","audit","expected","t1dx_check","items","agreement","event_flow","completion")
    code <- c("BEGIN ISOLATION LEVEL REPEATABLE READ;","SET LOCAL search_path=pg_catalog,pg_temp;",
              if(demo) sprintf("CREATE SCHEMA %s; CREATE SCHEMA %s;",cdm,inp),sprintf("CREATE SCHEMA %s;",out),core)
    if(demo) {
      # Execute exactly the same SELECT and INSERT statements submitted to HADES.
      templates <- vapply(defs$cohortId,function(i)cohortSql(out,i),character(1))
      if(nzchar(Sys.getenv("SQ_SQLRENDER_JAR"))) {
        args <- c("-cp",shQuote(Sys.getenv("SQ_SQLRENDER_JAR")),"tests/Render.java")
        rendered <- system2(Sys.getenv("SQ_JAVA","java"),args,input=templates,stdout=TRUE)
        if(!is.null(attr(rendered,"status"))) stop("SqlRender Java check failed")
        templates <- rendered
        message("Using OHDSI SqlRender Java engine for template rendering and PostgreSQL translation")
      } else {
        templates <- gsub("@cohort_database_schema.@cohort_table","pilot.portable_cohort",templates,fixed=TRUE)
      }
      code <- c(code,"CREATE TABLE pilot.portable_cohort (LIKE pilot.sq_candidates);",templates,sqlText("tests/assertions.sql",pars))
      tables <- c(tables,"tests")
    }
    emit <- vapply(tables,function(t) sprintf("\\echo @@%s\nCOPY (SELECT * FROM %s.sq_%s ORDER BY 1,2,3) TO STDOUT WITH (FORMAT CSV,HEADER);",t,out,t),character(1))
    res <- dbRun(c(code,emit,"\\echo @@engine","COPY (SELECT current_setting('server_version') AS postgresql) TO STDOUT WITH (FORMAT CSV,HEADER);","COMMIT;"))
    folder <- if(demo) "results/demo" else if(Sys.getenv("PGUSER")=="sqdemo" && startsWith(out,"test_")) file.path(tempdir(),out) else file.path("results/local",out)
    exportBlocks(res,folder,c(tables,"engine"))
    writeLines(c(paste("R",getRversion()),paste("profiles",paste(profiles,collapse=",")),paste(names(cfg),unlist(cfg)),paste('clinical',103L %in% defs$cohortId),paste('definitions',paste(defs$cohortId,collapse=',')),
       paste("code",names(tools::md5sum(scripts)),tools::md5sum(scripts))),file.path(folder,"run.txt"))
    if(demo) {
      checks <- read.csv(file.path(folder,"tests.csv"))
      stopifnot(all(checks$passed=="t"))
      message(nrow(checks)," synthetic regression checks passed.")
      print(read.csv(file.path(folder,"metrics.csv")),row.names=FALSE)
    }
    if(mode=="demo-hades") hadesStep(cdm,out,defs,TRUE)
    if(mode=="check") {
      source("tests/context.R",local=TRUE)
      source("tests/response.R",local=TRUE)
      # Exercise the same source read path as site runs in a disposable DB.
      source("tests/site_checks.R",local=TRUE)
      siteChecks(folder)
    }
    message("Local results in ",folder)
    invisible(folder)
  }
  if(demo) withDemoDatabase(build) else build()
}
if(sys.nframe()==0L) {
  args <- commandArgs(trailingOnly=TRUE)
  runStudy(if(length(args)) args[1L] else "demo")
}
