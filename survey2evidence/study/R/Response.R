# Independent eligible people, one binary endpoint, categorical baseline strata.
# No packages required. See docs/Response.md before use.
surveyResponse <- function(y, x, delta=log(c(0.5,1,2)), B=2000L, seed=2026L,
                           minCell=10L, id=NULL) {
  n <- length(y)
  int1 <- function(a, lo) is.numeric(a) && length(a)==1L && is.finite(a) &&
    a==floor(a) && a>=lo && a<=.Machine$integer.max
  if (!n || n>.Machine$integer.max || !is.null(dim(y)) ||
      !(is.numeric(y) || is.logical(y)) || any(is.nan(y)) ||
      any(!is.na(y) & !y %in% c(0,1))) stop("y must be a nonempty vector of 0, 1 or NA.")
  if (length(x)!=n || !is.null(dim(x)) || !is.atomic(x) || anyNA(x) ||
      (is.numeric(x) && any(!is.finite(x))) || anyNA(as.character(x)) ||
      any(!nzchar(trimws(as.character(x))))) stop("Provide a known stratum for each person.")
  if (!is.null(id) && (!is.atomic(id) || !is.null(dim(id)) || length(id)!=n ||
      anyNA(id) || anyDuplicated(id) || any(!nzchar(trimws(as.character(id))))))
    stop("Person IDs must be complete and unique.")
  if (!is.numeric(delta) || !is.null(dim(delta)) || any(!is.finite(delta)))
    stop("Supply finite log-odds shifts.")
  if (!int1(B,0L) || !int1(seed,0L) || !int1(minCell,1L))
    stop("Check B, seed and minCell.")
  delta <- sort(unique(c(0,delta)))
  x <- factor(x)
  k <- nlevels(x)
  # Rows are strata, columns are yes, no and missing.
  counts <- cbind(tabulate(as.integer(x[y %in% 1]), k),
                  tabulate(as.integer(x[y %in% 0]), k),
                  tabulate(as.integer(x[is.na(y)]), k))
  storage.mode(counts) <- "double"
  yes <- counts[,1]
  no <- counts[,2]
  miss <- counts[,3]
  r <- yes+no
  N <- r+miss
  R <- sum(r)
  rate <- r/N
  p <- ifelse(r>0, yes/r, NA_real_)
  w <- ifelse(r>0, N/r, NA_real_)
  supported <- all(r>0)
  ess <- if (supported) n^2/sum(r*w^2) else NA_real_
  boundary <- miss>0 & r>0 & (yes==0 | no==0)
  strata <- data.frame(stratum=levels(x),target=N,known=r,yes=yes,no=no,
                       missing=miss,coverage=rate,respondentRisk=p,weight=w,
                       noSupport=r==0,logitBoundary=boundary,
                       sparseOutcome=pmin(yes,no)<minCell)
  # All approximations use a declared finite-sample QA rule, not a universal cutoff.
  diagnostics <- data.frame(target=n,known=R,coveredTarget=sum(N[r>0])/n,
                            minCoverage=min(rate),maxWeight=if (supported) max(w) else NA_real_,
                            effectiveN=ess,relativeESS=if (supported) ess/R else NA_real_,
                            supported=supported,B=B,seed=seed,minCell=minCell)
  bounds <- c(lower=sum(yes)/n,upper=(sum(yes)+sum(miss))/n)
  flags <- c(if (!supported) "uncovered_stratum",
             if (any(boundary)) "nonzero_delta_undefined",
             if (any(strata$sparseOutcome)) "sparse_outcome_cells",
             if (min(rate)<0.2) "low_coverage",
             if (supported && ess/R < 0.5) "low_relative_ESS",
             if (B>0 && B<1000) "too_few_bootstrap_replicates")
  estimate <- function(z) {
    obs <- z[,1]+z[,2]
    rem <- z[,3]
    atRisk <- obs+rem
    total <- sum(atRisk)
    ans <- sum(obs)
    pos <- sum(z[,1])
    adjusted <- rep(NA_real_,length(delta))
    # No filling, pooling or removal of strata with zero observations.
    if (all(obs>0)) {
      risk <- z[,1]/obs
      adjusted[delta==0] <- sum(atRisk*risk)/total
      incl <- rem>0
      if (all(risk[incl]>0 & risk[incl]<1)) {
        logits <- stats::qlogis(risk[incl])
        adjusted[delta!=0] <- vapply(delta[delta!=0],function(d)
          (pos+sum(rem[incl]*stats::plogis(logits+d)))/total,numeric(1))
      }
    }
    c(ans/total, if (ans>0) pos/ans else NA_real_,adjusted)
  }
  point <- estimate(counts)
  reasons <- rep("ok",length(point))
  reasons[1] <- if (min(R,n-R)<minCell) "sparse_coverage" else "ok"
  reasons[2] <- if (!R) "no_answers" else if (min(sum(yes),sum(no))<minCell)
    "sparse_outcome" else "ok"
  adj <- 2L+seq_along(delta)
  if (!supported) reasons[adj] <- "uncovered_stratum" else {
    if (any(strata$sparseOutcome)) reasons[adj] <- "sparse_stratum"
    if (any(boundary)) reasons[adj[delta!=0]] <- "logit_boundary"
  }
  if (B<1000L) reasons[reasons=="ok"] <- if(B==0L) "disabled" else "few_replicates"
  lower <- upper <- rep(NA_real_,length(point))
  valid <- rep(NA_integer_,length(point))
  eligible <- which(reasons=="ok")
  if (length(eligible)) {
    hadSeed <- exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE)
    if (hadSeed) oldSeed <- get(".Random.seed",envir=.GlobalEnv)
    on.exit({
      if (hadSeed) assign(".Random.seed",oldSeed,envir=.GlobalEnv)
      else if (exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE)) rm(".Random.seed",envir=.GlobalEnv)
    },add=TRUE)
    set.seed(seed)
    # Exact compression of the iid person bootstrap into the 3*k cell counts.
    boot <- replicate(B,estimate(matrix(stats::rmultinom(1L,n,as.vector(counts)),nrow=k)))
    for (j in eligible) {
      valid[j] <- sum(is.finite(boot[j,]))
      if (valid[j]!=B) {
        reasons[j] <- "unsupported_resample"
      } else {
        ci <- stats::quantile(boot[j,],c(.025,.975),names=FALSE)
        if (ci[1]>=ci[2]) reasons[j] <- "degenerate_ci" else {
          lower[j] <- ci[1]
          upper[j] <- ci[2]
        }
      }
    }
  }
  estimates <- data.frame(method=c("coverage","complete_case",
                           ifelse(delta==0,"standardized_MAR","sensitivity")),
                          delta=c(NA_real_,NA_real_,delta),estimate=point,lower95=lower,
                          upper95=upper,validReplicates=valid,ciStatus=reasons)
  list(estimates=estimates,strata=strata,diagnostics=diagnostics,bounds=bounds,flags=flags)
}
