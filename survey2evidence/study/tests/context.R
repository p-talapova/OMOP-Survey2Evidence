source("R/Context.R")
local({
  d <- as.Date("2026-01-01")
  h <- function(sub="self",kind="ever",ans="yes",av=d-1,...) classifyHistory(sub,kind,ans,av,d,...)
  stopifnot(h()$label=="personal_ever", !h()$currentPositive,
     h("relative")$label=="family_ever_yes",h(kind="ever_told")$label=="personal_ever_told",
     h(kind="current",ans="no")$label=="explicit_no_current",h(ans="skip")$label=="skip",
     h(av=d)$label=="not_available_before_index",
     h(kind="episode",earliest=d-3,latest=d-3)$datedPersonalEpisode,
     !h(kind="episode",earliest=d-4,latest=d-2)$datedPersonalEpisode,
     h(kind="resolved",earliest=d-5,latest=d+1)$label=="review_date_precision",
     !h(kind="current")$independentDiagnosis)
  tu <- data.frame(person=c(1,1,2),tumorKey=c("A","B","A"),diagnosed=d-c(60,40,10))
  link <- function(k,z,when=d-2,av=d) tumorLink(1,k,z,when,av,d,tu)
  stopifnot(link("A","clinical_stage")=="linked_clinical_stage",
    link("B","pathologic_stage")=="linked_pathologic_stage",
    link(NA,"recurrence")=="unlinked",link("B","recurrence",d-55)=="review_recurrence",
    link("A","metastasis",av=d+1)=="not_available",
    link("A","family")=="retain_family",link("B","symptom")=="retain_symptom",
    link("A","new_primary")=="check_registry_multiple_primary_rules")
  risk <- recordedRisk(1:5,c(10,10,20,30,84),c(1,2,0,1,0))
  stopifnot(isTRUE(all.equal(risk$recorded,.5)),isTRUE(all.equal(risk$deathFirst,.2)),
    abs(risk$eventFree-.3)<1e-9, inherits(try(recordedRisk(1:2,c(5,10),c(1,0)),silent=TRUE),"try-error"),
    inherits(try(recordedRisk(c(1,1),c(10,40),c(1,2)),silent=TRUE),"try-error"))
  cat("History, tumor linkage and competing event examples passed.\n")
})
