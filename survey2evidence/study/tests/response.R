# Run from survey2evidence/study with Rscript --vanilla tests/response.R
source("R/Response.R")
local({
  fail <- function(expr) inherits(try(force(expr),silent=TRUE),"try-error")
  close <- function(a,b) isTRUE(all.equal(unname(a),unname(b),tolerance=1e-10))
  d <- data.frame(id=1:400, x=rep(c("A","B"),each=200),
                  y=rep(c(1,0,NA,1,0,NA),c(30,120,50,40,10,150)))
  set.seed(42L)
  before <- .Random.seed
  s <- with(d, surveyResponse(y,x,id=id))
  stopifnot(identical(before,.Random.seed), identical(s,with(d,surveyResponse(y,x,id=id))),
            close(s$bounds,c(.175,.675)),close(s$diagnostics$effectiveN,150),
            close(s$estimates$estimate,c(.5,.35,(70+50/9+150*2/3)/400,.5,(70+50/3+150*8/9)/400)),
            all(s$estimates$ciStatus=="ok"), all(s$estimates$validReplicates==2000L),
            all(s$estimates$lower95<s$estimates$estimate),all(s$estimates$upper95>s$estimates$estimate))
  a <- surveyResponse(c(0,1,NA),c("a","a","b"))
  stopifnot(!a$diagnostics$supported, all(is.na(a$estimates$estimate[3:5])),
            close(a$diagnostics$coveredTarget,2/3), close(a$bounds,c(1/3,2/3)))
  z <- surveyResponse(rep(NA,5),rep(1,5))
  stopifnot(close(z$bounds,c(0,1)),is.na(z$estimates$estimate[2]))
  b <- surveyResponse(c(1,NA,1),rep(1,3))
  stopifnot(close(b$estimates$estimate[4],1), all(is.na(b$estimates$estimate[c(3,5)])),
            all(is.na(b$estimates$lower95)))
  full <- surveyResponse(c(FALSE,TRUE),c(1,2))
  stopifnot(close(full$estimates$estimate,c(1,.5,.5,.5,.5)),close(full$bounds,c(.5,.5)))
  single <- surveyResponse(rep(c(1,0,NA),50),rep("a",150),B=1000)
  stopifnot(close(single$estimates$estimate[4],.5),all(single$estimates$ciStatus=="ok"))
  rare <- surveyResponse(c(1,0,NA,1,0,NA),rep(c("a","b"),each=3),minCell=1,B=1000)
  stopifnot(rare$estimates$ciStatus[4]=="unsupported_resample",is.na(rare$estimates$lower95[4]))
  stopifnot(fail(surveyResponse(c(1,2),1:2)),fail(surveyResponse(c(1,0),c("a",NA))),
            fail(surveyResponse(c(1,0),1:2,id=c(3,3))),fail(surveyResponse(c(1,0),1:2,delta=Inf)),
            fail(surveyResponse(c(1,0),1:2,B=-1)),fail(surveyResponse(NaN,1)))
  if (dir.exists("results/demo")) write.csv(s$estimates,"results/demo/response_example.csv",row.names=FALSE)
  print(s$estimates,row.names=FALSE,digits=4)
  print(s$diagnostics,row.names=FALSE)
  cat("Synthetic response analysis and safeguards passed.\n")
})
