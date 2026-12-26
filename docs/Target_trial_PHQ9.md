# Depression symptoms 90 days after starting sertraline or escitalopram

**Target trial protocol and statistical analysis plan · Draft for methods review**

18 December 2026 · One primary contrast per participating data source

## Research question

Among adults treated for major depressive disorder (MDD) who could plausibly start either drug, how would mean PHQ-9 symptom burden on day 90 among survivors differ under initial dispensing of sertraline versus escitalopram? The agents have been studied head to head [1]. This protocol specifies a new observational comparison using patient-reported symptoms [2]. It contains no treatment results. Study dates, qualifying sites, concept sets and feasibility decisions require registration before treatment-specific outcome summaries are examined.

## Target trial and emulation

| Component | Target trial | OMOP emulation |
|---|---|---|
| Setting | Outpatient treatment of unipolar MDD with access to both agents | Practices with linked outpatient dispensing, enrollment, mortality and dated PHQ-9 capture. Restrict to calendar periods with both drugs available and stable measurement processes. |
| Eligibility | Age ≥18, current MDD, baseline PHQ-9 of 10–27, eligible for either treatment, no antidepressant in the previous year | Require 365 days of prior continuous drug and clinical coverage, outpatient MDD in days −30 through −1 and a valid self-report in that window. Exclude any antidepressant dispensing or supply overlapping days −365 through −1, recorded bipolar or psychotic disorder in available history, and documented contraindications to either agent. |
| Assignment | Randomly allocate and dispense one oral agent at entry | Identify first eligible single-agent dispensing across both arms. Exclude additional same-day antidepressants. Use verified dispensed products in DRUG_EXPOSURE, remove reversals and collapse duplicate claims. Prescription orders alone do not qualify. |
| Time zero | Treatment allocation and initiation coincide | Day 0 is the dispensing date for both arms. Assess eligibility beforehand. Include one entry per person. Neither a refill nor a future score determines entry [3,4]. |
| Strategies | Start sertraline or escitalopram at a usual clinician-selected dose, then receive usual care | Classify by first dispensing. Retain discontinuation, dose changes, switches, augmentation, psychotherapy and hospitalization in the assigned arm. Report their frequencies. Actual ingestion and sustained treatment effects are outside this contrast. |
| Outcome | Standardized PHQ-9 assessment on day 90 for each survivor | Use actual assessment days 60–120 to estimate the marginal symptom trajectory at day 90. Assess mortality separately. |
| Follow-up | From allocation through day 90 | Retain surrounding measurements through day 120 for modeling. End accrual 120 days before the common complete data cutoff, allowing for reporting lag. Do not require 120 days of individual follow-up. |

Resolve the outpatient indication through a validated prescription link where available. Otherwise, review a blinded stratified sample of recent MDD records for competing indications, dispensing dates and eligibility. Finalize ingredient descendants, antidepressant washout list, MDD exclusions, contraindications and source-type codes with local clinicians. Document evidence gaps such as cash purchases and previous treatment outside the network.

## Primary estimand

Let $A=1$ denote initial sertraline and $A=0$ escitalopram. Let $X$ contain pretreatment covariates, $e(X)=P(A=1\mid X)$ and $h(X)=e(X)\{1-e(X)\}$. This defines a site-specific population giving greater weight to patients whose measured characteristics support either treatment [5]. Let $S^a_d$ indicate being alive through day $d$ under strategy $a$. Define $Y^a_d$ as the PHQ-9 score that would be obtained by a standardized assessment that day, under the natural care history following initiation. The score is defined only while alive.

$$
\mu_a(d)=\frac{E[h(X)S^a_dY^a_d]}{E[h(X)S^a_d]},
\qquad \Delta_{90}=\mu_1(90)-\mu_0(90).
$$

The numerator integrates scores over survivors only. Negative differences indicate fewer symptoms among sertraline-strategy survivors. Report both arm means, the difference in PHQ-9 points and overlap-weighted mortality through day 90. The two survivor groups can differ. This contrast of policy-specific means cannot isolate a symptom effect among people who would survive under either strategy [6]. Never assign death a PHQ-9 score or model it as ordinary nonresponse. A supplementary joint endpoint is the probability of being alive with PHQ-9 below 10 at day 90, with deaths counted as failures.

## Outcome ascertainment

Verify standard mappings for the reported total, including LOINC 44261-6 [7]. Check instrument, language, version, mode, administration ID, respondent, completion time and source corrections. Use integer totals 0–27 from the original nine-item instrument. Exclude proxy responses, incompatible versions, panel identifiers and unverified reconstructions. The reported score reflects symptoms over the preceding two weeks. Use completion date rather than database load date.

Use the last valid pre-index assessment and require that its result was available before dispensing. Keep all distinct follow-up days. For repeated entries within day, resolve corrected copies first, then choose the earliest valid completion by timestamp. Flag unresolved conflicting ties as missing for that day. Count excluded records by reason. Scores after death trigger source review. The nearest score within days 60–120 and paired change among completers are descriptive summaries. They cannot substitute for a common day-90 assessment.

## Identification and adjustment

Estimate the treatment propensity within each site using logistic regression with prespecified nonlinear terms for age, severity and utilization. Include calendar period and practice, sex, baseline score and recency, prior symptom trajectory, illness duration, anxiety, suicidality, substance use, psychiatric encounters, relevant comorbidities, pregnancy, co-medications, remote antidepressant history, psychotherapy, insurance, deprivation and prior survey participation where recorded. Prespecify severity-by-age and practice-by-period interactions where supported. Review measured proxies for patient preference, formulary constraints and prior response. Restrict to periods with comparable ascertainment. Handle incomplete baseline confounders by multiple imputation under a documented missing-at-random model including treatment, outcome history, survival and response indicators. Require baseline score and treatment to be observed. An absent variable across an entire site needs separate bias assessment.

The causal interpretation requires consistency of the initiation interventions, no material interference, exchangeability of initiation given $X$, treatment overlap and comparable outcome measurement. Sequential exchangeability and positivity must also hold for retention and assessment given observed history. A patient seeking care because of unrecorded worsening threatens the assessment assumption even after excellent baseline balance.

## Estimator

Construct one row per person-day while alive and observable. Define history $H_{d-1}$ through the previous day, including $A,X$, prior scores and their timing, clinical contacts, hospitalizations, medication changes, documented invitations and previous nonresponse. Post-index history enters selection models only.

1. **Treatment.** Set $b_i=1-\hat e_i$ for sertraline and $b_i=\hat e_i$ for escitalopram.
2. **Loss of observation.** Estimate $G_i(d)$ as the product from day 1 through $d$ of conditional probabilities of remaining observable given prior retention, survival and history. Fit pooled daily logistic models with flexible time. Censor at loss of reliable coverage. A day without a visit is still observable under continuous coverage. Use linked vital status after coverage loss for mortality estimation.
3. **Intermittent assessment.** For each eligible day 60–120, estimate $p_i(d)$, the conditional probability of a valid score that day among retained survivors. Use a pooled logistic model with time splines, weekdays, practice, treatment interactions, time since last score and the remaining history. If invitation is necessary and recorded, factor this into invitation and completion probabilities using the documented invitation interval. Otherwise model valid capture jointly. A missed assessment leaves the person eligible next day. Do not multiply response probabilities across days [8,9].
4. **Outcome.** For observed scores fit a weighted marginal model separately by arm, using an identity link and natural cubic spline basis $B(d)$ with boundary knots 60 and 120 and internal knots 75, 90 and 105. Use working independence and the following estimating equation over retained, alive, measured person-days.

$$
\sum_{i:A_i=a}\sum_{d\ \mathrm{observed}}
\frac{b_i}{\hat G_i(d)\hat p_i(d)}
B(d)\left\{Y_i(d)-B(d)^\top\hat\beta_a\right\}=0,
\qquad \hat\mu_a(90)=B(90)^\top\hat\beta_a .
$$

Each day uses its own survivor risk set. Death after day 90 does not exclude earlier scores. Estimation from neighboring days additionally assumes an adequate smooth mean trajectory. Without local support near day 90, the data cannot justify interpolation. Estimate mortality as the treatment-weighted proportion dead using complete registry linkage. For the joint endpoint multiply each strategy's survival probability by its weighted survivor probability of scoring below 10, estimated using the same time basis with a logistic link.

## Diagnostics, uncertainty and decisions

Inspect propensity distributions, unweighted and weighted standardized differences, variance ratios, coverage loss, assessment timing, response by baseline severity, weight tails and observation probabilities by practice and arm. Assess calibration of retention and assessment models. Compare measured survivors after selection weighting with corresponding risk sets. Preserve person-level clustering by summing analysis weights within person before computing effective sample size, $(\sum w_i)^2/\sum w_i^2$, in days 83–97.

**Proposed pilot gates.** Withhold causal interpretation for unreliable mortality or dispensing, structural absence of assessment in a target stratum, unresolved critical confounding, or absent local support in either arm. Flag absolute standardized differences above 0.10 for key covariates or local effective sample size below 100 per arm for mandatory redesign or descriptive reporting. These are operating choices. Before registration, simulate precision under blinded site-specific missingness, score variability and clustering. Require a projected 95% interval half-width of at most one point for the primary contrast. Log amendments before examining comparative results.

Obtain 95% percentile intervals from 1,000 bootstrap samples resampling practices and retaining whole patient histories, assigning each person to the index practice. Repeat imputation, all model fits and contrasts within each replicate, averaging across imputations. Start with 20 imputations and check Monte Carlo error. Report failed replicates. With few independent practices, seek a prespecified small-cluster analysis before inference. Treat secondary comparisons as exploratory.

## Sensitivity analyses and reporting

- Vary follow-up support to days 75–105, compare exact day 90 where feasible, and restrict baseline to days −14 through −1. Compare alternative time curves and selection weights capped at the arm-specific 99th percentile.
- Fit a complementary model for score conditional on arm, day, baseline variables and observed history. Predict day-90 scores for survivors without a measurement, using history available up to loss and time since last contact for those who left. Retain observed scores. Shift the missing-score predictions by −4 to +4 points in one-point steps in each arm, respecting score bounds. Average over survivors with treatment weights alone. Vary loss and intermittent nonresponse separately. Show the zero-shift estimate alongside the primary result and report combinations that reverse the contrast. Treat this grid as a stress test. Quantify residual confounding by varying a hypothetical factor's weighted prevalence difference and conditional score association.
- As temporal negative controls, in sites with extended history compare pretreatment symptom slope and prior questionnaire return using future treatment labels in days −540 to −366. Require two scores for the slope and a recorded invitation for return. Avoid outcomes forced into balance by the fitted model. Check whether observed imbalances reflect prescribing decisions, subgroup selection or differential capture. A null control cannot certify exchangeability [10].
- Publish site-level results and diagnostics under disclosure controls. Compare eligible initiators with those lacking baseline PHQ-9. Each site's overlap population depends on local prescribing and measurement. Pool only after agreeing on a common target and transport assumptions.

Use CohortGenerator for arm membership and FeatureExtraction for baseline features. CohortMethod can support propensity diagnostics. Its documented logistic, Poisson and Cox outcome models do not implement this continuous, response-weighted trajectory [11]. The daily data, weights, estimator and bootstrap require a separate tested analysis module.

## References

1. Ventura D, Armstrong EP, Skrepnek GH, Erder MH. Escitalopram versus sertraline in the treatment of major depressive disorder. A randomized clinical trial. Curr Med Res Opin. 2007, 23(2), 245–50. [doi 10.1185/030079906X167273](https://doi.org/10.1185/030079906X167273).
2. Kroenke K, Spitzer RL, Williams JB. The PHQ-9. Validity of a brief depression severity measure. J Gen Intern Med. 2001, 16(9), 606–13. [doi 10.1046/j.1525-1497.2001.016009606.x](https://doi.org/10.1046/j.1525-1497.2001.016009606.x).
3. Hernán MA, Robins JM. Using big data to emulate a target trial when a randomized trial is not available. Am J Epidemiol. 2016, 183(8), 758–64. [doi 10.1093/aje/kwv254](https://doi.org/10.1093/aje/kwv254).
4. Lund JL, Richardson DB, Stürmer T. The active comparator, new user study design in pharmacoepidemiology. Historical foundations and contemporary application. Curr Epidemiol Rep. 2015, 2(4), 221–8. [doi 10.1007/s40471-015-0053-5](https://doi.org/10.1007/s40471-015-0053-5).
5. Li F, Thomas LE, Li F. Addressing extreme propensity scores via the overlap weights. Am J Epidemiol. 2019, 188(1), 250–7. [doi 10.1093/aje/kwy201](https://doi.org/10.1093/aje/kwy201).
6. Kurland BF, Heagerty PJ. Directly parameterized regression conditioning on being alive. Analysis of longitudinal data truncated by deaths. Biostatistics. 2005, 6(2), 241–58. [doi 10.1093/biostatistics/kxi006](https://doi.org/10.1093/biostatistics/kxi006).
7. Regenstrief Institute. [LOINC 44261-6. Patient Health Questionnaire 9 item total score](https://loinc.org/44261-6).
8. Cole SR, Hernán MA. Constructing inverse probability weights for marginal structural models. Am J Epidemiol. 2008, 168(6), 656–64. [doi 10.1093/aje/kwn164](https://doi.org/10.1093/aje/kwn164).
9. Lin H, Scharfstein DO, Rosenheck RA. Analysis of longitudinal data with irregular, outcome-dependent follow-up. J R Stat Soc Series B Stat Methodol. 2004, 66(3), 791–813. [doi 10.1111/j.1467-9868.2004.b5543.x](https://doi.org/10.1111/j.1467-9868.2004.b5543.x).
10. Lipsitch M, Tchetgen Tchetgen E, Cohen T. Negative controls. A tool for detecting confounding and bias in observational studies. Epidemiology. 2010, 21(3), 383–8. [doi 10.1097/EDE.0b013e3181d61eeb](https://doi.org/10.1097/EDE.0b013e3181d61eeb).
11. OHDSI. [CohortGenerator](https://ohdsi.github.io/CohortGenerator/articles/UsingTemplateCohorts.html), [FeatureExtraction](https://ohdsi.github.io/FeatureExtraction/reference/getDbCovariateData.html) and [CohortMethod](https://ohdsi.github.io/CohortMethod/). Software documentation.
