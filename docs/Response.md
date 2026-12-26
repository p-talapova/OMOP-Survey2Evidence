# Binary outcomes with incomplete ascertainment

## Start with the population

The module estimates the fraction with a positive binary response among people eligible at a fixed index. An observed answer, a clinical diagnosis and an event first documented in follow-up are different endpoints. Choose one before constructing the denominator.

For the T1DX example, define the target as people with a qualifying registry visit, regardless of whether their current CGM status was recorded. Select one index visit per person and retain every eligible person by a left join. The endpoint is reported or recorded CGM use at that visit. A “Yes” for the connected pen question conveys no information about CGM. A device record may help validate the endpoint if its source is independent.

Keep an audit of invitation, completion, item presentation, refusal, uncertain response, conflicting answers, source linkage and usable values. The code estimates *usable outcome coverage*, which can differ from the survey response rate. If the eligible frame is unavailable, report estimates among respondents only. If a question is structurally inapplicable, define the eligible subset before modeling missingness. An unobserved applicable answer and an undefined outcome require different handling. Death before assessment may make a score undefined.

## Local use

Use `python -m survey2evidence response` at the project root. For the optional R reference, run `Rscript --vanilla tests/response.R` from survey2evidence/study for the independent synthetic worked example. No additional R packages are required. See [the Python example](Python_response.md) for the main interface. The examples below show the reference R implementation. For a site analysis, join the selected profile of `sq_binary` to a prespecified categorical baseline stratum known for every member of the target. Confirm row counts and uniqueness before and after this join. An inner join to a covariate table can silently remove people.

```r
source("R/Response.R")
# d has one row per eligible person and one profile
stopifnot(nrow(d) == n_eligible, !anyDuplicated(d$person_id),
          !anyNA(d$baseline_stratum))
table(d$result, useNA = "always")
# Resolve source errors first. Review each remaining unclassified reason.
y <- match(d$result, c("no", "yes")) - 1L
fit <- surveyResponse(y, d$baseline_stratum, id=d$person_id,
                      delta=log(c(0.5, 1, 2)), B=2000L, seed=2026L)
fit$diagnostics
fit$strata
fit$flags
fit$estimates
fit$bounds
```

The function accepts 0, 1 or NA. Pass `id` to enforce one row per person. Keep strata and diagnostic outputs local pending review for disclosure risk.

## Estimation

In each baseline stratum $h$, let $N_h$ count eligible people, $r_h$ count usable answers and $a_h$ count positives. Let $N$, $R$ and $A$ be their respective totals. The observed positive fraction $A/R$ answers the respondent question. Coverage is $R/N$. With no restrictions on missing binary outcomes, the full cohort fraction lies between $A/N$ and $(A+N-R)/N$. These bounds represent identification uncertainty for the observed cohort. They do not incorporate sampling error or misclassification.

If response is independent of the unobserved outcome conditional on $h$, every stratum has response support, and recorded answers validly measure the construct, direct standardization gives [1]

$$
\widehat p_{MAR}=\sum_h\frac{N_h}{N}\frac{a_h}{r_h}.
$$

This equals weighting respondents by $w_h=N_h/r_h$. The baseline strata should account for common determinants of response and the endpoint, for example age band, prior care utilization and site. A balance check on included strata follows mechanically from these weights and cannot verify conditional missing at random. Omitted severity, changing invitation rules and unmeasured access to care can still bias inference.

For sensitivity analysis, set $p_h=a_h/r_h$. The parameter $\delta$ shifts the log odds of a positive outcome in nonrespondents relative to respondents within each stratum [2,3]. The code implements a direct pattern-mixture calculation.

$$
\widehat p(\delta)=\frac{A+\sum_h(N_h-r_h)\operatorname{expit}\{\operatorname{logit}(p_h)+\delta\}}{N}.
$$

Zero reproduces the standardized estimate. The shift is specified externally. Elicit plausible values using follow-up audits or subject expertise, and test values that could change the study conclusion. A single shift describes a common residual departure across strata. Consider separate scenarios by missingness reason when refusal and loss to follow-up are substantively different.

## Synthetic example

| Baseline stratum | Eligible | Known | Positive | Coverage | Positive among known | Response weight |
|---|---:|---:|---:|---:|---:|---:|
| A | 200 | 150 | 30 | 75% | 20% | 1.33 |
| B | 200 | 50 | 40 | 25% | 80% | 4.00 |

The 200 respondents overrepresent stratum A. Positivity is 35% among respondents and 50% after standardization to the equal-sized target strata. Odds ratios of 0.5 and 2 for unresolved outcomes give 43.89% and 55.00%. With no assumptions about those outcomes, the bounds widen to 17.5%–67.5%. These figures are entirely synthetic.

## Uncertainty and stopping rules

The percentile bootstrap resamples independent people from a superpopulation [4]. Drawing multinomial counts over stratum by outcome cells is equivalent here to resampling whole rows. Each replicate re-estimates target shares, coverage and risks. Intervals are pointwise and conditional on the specified shift and analysis choices. Use `B=0` for descriptive estimates alone. A census of a fixed registry requires a stated inference target before attaching sampling intervals.

- A target stratum with zero answers blocks standardization and sensitivity estimates. The fraction of the target in supported strata is `coveredTarget`. Never discard unsupported people silently.
- For an incompletely observed stratum with all known answers positive or all negative, shifted log odds are undefined. The function keeps the MAR plug-in estimate and withholds nonzero shifts. No continuity correction is imposed.
- The diagnostic effective sample size is $(\sum_i w_i)^2/\sum_i w_i^2$ over respondents. It is 150 in the example. Relative ESS below 0.5 or stratum coverage below 0.2 triggers a review flag. Effective sample size summarizes weight concentration and does not certify precision.
- The demonstration suppresses intervals with fewer than 1,000 replicates or sparse original cells. The default minimum is 10 for known and missing counts for coverage, positive and negative counts overall for respondent positivity, and each stratum's positive and negative counts for adjusted estimates. Unsupported replicates invalidate the affected interval. No failed replicates are silently dropped. These are illustrative engineering safeguards. Calibrate the thresholds and evaluate coverage by simulation under the planned study design.

For clustered sites, repeated visits, informative observation times or unequal selection probabilities, redesign the estimator and variance calculation. A probability survey may require official sampling weights, sampling strata, primary sampling units or replicate weights [5]. Check existing nonresponse adjustments before applying additional weights. For PHQ-9 trajectories, use an analysis appropriate to repeated numerical scores. A binary threshold changes the estimand. This module alone cannot identify causal effects, correct clinical misclassification or justify inference beyond the eligible frame.

## References

1. Seaman SR, White IR. Review of inverse probability weighting for dealing with missing data. Stat Methods Med Res. 2013, 22(3), 278–295. [doi 10.1177/0962280210395740](https://doi.org/10.1177/0962280210395740).
2. White IR, Carpenter J, Horton NJ. A mean score method for sensitivity analysis to departures from the missing at random assumption in randomised trials. Stat Sin. 2018, 28(4), 1985–2003. [doi 10.5705/ss.202016.0308](https://doi.org/10.5705/ss.202016.0308).
3. National Research Council. The prevention and treatment of missing data in clinical trials. Washington, DC. National Academies Press, 2010. [doi 10.17226/12955](https://doi.org/10.17226/12955).
4. Efron B. Bootstrap methods. Another look at the jackknife. Ann Stat. 1979, 7(1), 1–26. [doi 10.1214/aos/1176344552](https://doi.org/10.1214/aos/1176344552).
5. National Center for Health Statistics. NHANES tutorials. [Weighting](https://wwwn.cdc.gov/nchs/nhanes/tutorials/weighting.aspx) and [variance estimation](https://wwwn.cdc.gov/nchs/nhanes/tutorials/varianceestimation.aspx).
