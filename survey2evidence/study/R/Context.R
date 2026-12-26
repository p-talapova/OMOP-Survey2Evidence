# Rules for already curated statements. No NLP and no CDM mutation.
# Input supports a closed uncertain interval [earliest,latest] for a positive
# event, if independently recorded or defensibly derived from source precision.
classifyHistory <- function(subject, construct, answer, available, index,
                            earliest=as.Date(NA_character_), latest=as.Date(NA_character_)) {
  stopifnot(length(subject)==1L, subject %in% c("self","relative","unknown"),
            length(construct)==1L,construct %in% c("current","ever","ever_told","resolved","episode"),
            length(answer)==1L,answer %in% c("yes","no","unknown","refused","skip","missing"),
            all(vapply(list(available,index,earliest,latest),function(x) inherits(x,"Date") && length(x)==1L,logical(1))),
            !is.na(index))
  state <- function(label,period="unplaced",positiveCurrent=FALSE,datedReport=FALSE) {
    data.frame(label=label,period=period,currentPositive=positiveCurrent,
               datedPersonalEpisode=datedReport,independentDiagnosis=FALSE,stringsAsFactors=FALSE)
  }
  if(is.na(available) || available>=index) return(state("not_available_before_index"))
  if(subject=="unknown") return(state("unresolved_subject"))
  if(!answer %in% c("yes","no")) return(state(answer))
  if(subject=="relative") return(state(paste0("family_",construct,"_",answer)))
  if(answer=="no") return(state(paste0("explicit_no_",construct)))
  if(construct=="current") return(state("current_at_assessment",positiveCurrent=TRUE))
  if(xor(is.na(earliest),is.na(latest)) || (!is.na(earliest) && (earliest>latest || earliest>available)))
    return(state("review_dates"))
  if(is.na(earliest)) return(state(paste0("personal_",construct)))
  if(latest>available) return(state("review_date_precision"))
  state(paste0("personal_",construct),if(earliest==latest) "exact" else "interval",
        datedReport=construct=="episode" && earliest==latest)
}

# Tumor identity must come from verified source linkage. This function does
# not infer a primary site, stage or recurrence from a survey or temporal proximity.
tumorLink <- function(person, tumorKey, kind, when, available, landmark, tumors) {
  stopifnot(is.data.frame(tumors),all(c("person","tumorKey","diagnosed") %in% names(tumors)),
    inherits(tumors$diagnosed,"Date"),all(vapply(list(when,available,landmark),
    function(d) inherits(d,"Date") && length(d)==1L,logical(1))), !is.na(landmark),
    length(person)==1L,!is.na(person),length(tumorKey)==1L,length(kind)==1L,
    kind %in% c("family","personal_history","symptom","clinical_stage","pathologic_stage",
                "posttherapy_stage","recurrence","metastasis","new_primary"))
  if(is.na(available) || available>landmark) return("not_available")
  if(kind %in% c("family","personal_history","symptom")) return(paste0("retain_",kind))
  if(is.na(tumorKey) || !nzchar(as.character(tumorKey))) return("unlinked")
  j <- which(tumors$person==person & tumors$tumorKey==tumorKey)
  if(length(j)!=1L) return("ambiguous_or_missing")
  if(is.na(when) || when>available || is.na(tumors$diagnosed[j])) return("review_time")
  if(kind=="recurrence" && when<=tumors$diagnosed[j]) return("review_recurrence")
  if(kind=="new_primary") return("check_registry_multiple_primary_rules")
  paste0("linked_",kind)
}

# Aalen-Johansen for time to first *documented* threshold crossing vs death.
# One row/person, no delayed entry. Resolve ties within an individual upstream.
# status 0 censored, 1 first recorded threshold, 2 death first. Everyone at day 0
# is eligible. Independent censoring is assumed. No extrapolation beyond support.
recordedRisk <- function(id, day, status, horizon=84L) {
  stopifnot(length(id)>0,!anyDuplicated(id),!anyNA(id),length(day)==length(id),
            length(status)==length(day),all(status %in% 0:2),is.numeric(day),
            all(is.finite(day)),all(day>0),length(horizon)==1L,is.finite(horizon),horizon>0)
  s <- 1; f <- 0; death <- 0
  for(t in sort(unique(day[status!=0 & day<=horizon]))) {
    n <- sum(day>=t)
    e <- sum(day==t & status==1)
    d <- sum(day==t & status==2)
    f <- f+s*e/n
    death <- death+s*d/n
    s <- s*(1-(e+d)/n)
  }
  if(max(day)<horizon && s>1e-12) stop("No observed risk set through the horizon")
  data.frame(day=horizon,recorded=f,deathFirst=death,eventFree=s,
             atRiskBeforeHorizon=sum(day>=horizon))
}
