# Choosing a study design for your research question

**Code** marks a scenario with a runnable example or a check covering part of the analysis. **Protocol** marks a proposed design and statistical method. Survey2Evidence uses Python and shared SQL, with optional integration into HADES through R. For every scenario, assess the source, validity and fitness of the available data for the specific question.

## 01 · Who saw the question and who answered it?

**Questionnaire · Code**

For each questionnaire version and survey wave, log every expected item and the branching rules that determine who should see it. Report three proportions separately. Among scheduled questionnaires, how many were delivered? Among applicable items, how many were displayed? Among displayed items, how many received a substantive answer? Measure completion of the entire form separately. Account for repeated attempts by the same person. A table of responses alone cannot establish the participation rate. Outputs include sq_opportunity, sq_completion and cohorts 400–402.

## 02 · Which response options do people select?

**Questionnaire · Code**

For a single-choice item, report the distribution of options among valid responses. For a multiple-choice item, report the proportion of people or administrations in which each option was selected. These proportions can sum to more than 100%. Use the selected unit of analysis as the denominator. A respondent who leaves a condition unchecked may never have been asked to rule it out. The sq_items table counts records, forms and people separately.

## 03 · What proportion of patients use CGM at the index visit?

**T1DX · Code**

Identify each person's first eligible visit from an independent registry and retrieve cgm_binary. Estimate the proportion answering Yes among those answering Yes or No. Also report the proportion with known status in the full cohort and counts of unknown, conflicting and missing responses. Assess assumptions about nonresponse before extending the estimate to the target population. Separately summarize cgm_use_perc, the percentage of time spent using continuous glucose monitoring over two weeks, among users with a valid value on the same form. This measure establishes neither the start date nor adherence to treatment.

## 04 · How can a complex survey estimate a population proportion?

**Statistics · Protocol**

Obtain the sampling frame and weights, together with strata and primary sampling units or the appropriate replicate weights. Estimate the proportion as a ratio of weighted totals. Follow the survey's instructions for variance estimation by Taylor linearization or replication. Use domain estimation for subgroups. Check whether the weights already account for nonresponse. Applying response weights to a clinical registry cannot by itself establish that the registry represents the general population [1].

## 05 · How much could missing responses change the estimate?

**Statistics · Code**

Obtain baseline characteristics independently of survey participation for everyone in the target population. Compare respondents with nonrespondents, check that each stratum contains usable responses and assess the effective sample size. Report the respondent estimate and a standardized estimate assuming that response and outcome are independent within baseline strata. Explore scenarios in which response depends on the unobserved outcome and present bounds that require neither assumption. The Python module implements a bootstrap for independent individuals. For clustered samples, resample at the level specified by the design.

## 06 · Do patient reports agree with clinical records?

**Phenotype · Code**

Use a common index date to cross-tabulate the two sources, retaining separate categories for missing and conflicting results. Check that the time periods are comparable and that clinical records were obtained independently of the questionnaire. For interpretable pairs, report positive and negative agreement. Account for pairing when estimating the difference between proportions. Sensitivity and specificity require a reference standard.

## 07 · Which phenotype should the study use?

**Phenotype · Protocol**

Validate three properties separately. Did the algorithm reproduce the answer, identify the clinical condition and assign the correct date? Choose the algorithm according to the variable's role and the consequences of error. Even a small false-positive rate can materially distort estimates for a rare outcome. Sample positive, negative and discordant records by stratum, conduct blinded review and account for sampling probabilities. Compare classification accuracy and the resulting clinical interpretation across sites [2].

## 08 · Is this a first occurrence, a past condition or a recurrent event?

**History · Code**

Distinguish onset, the date of the report and the date the information became available. Specify the required lookback period and verify completeness of capture. A year without a qualifying code can define the first recorded episode after a one-year gap. It cannot establish lifelong absence of disease. For family history, retain the relationship to the affected relative. The Python classifier operates on structured assertions and requires prior interpretation of any free text.

## 09 · How many DKA admissions occurred between visits?

**T1DX · Protocol**

For dka_events_inp_pro, retain the interval since the previous eligible visit. A report of two hospitalizations for diabetic ketoacidosis gives a count without establishing two admission dates. Compare the count with independently recorded admissions over the same interval. For nonoverlapping intervals with complete capture, estimate a person-time rate using a Poisson model with log duration as the offset. Check for overdispersion, repeated observations and whether visit frequency depends on event risk. Keep reported and documented counts separate to avoid double counting.

## 10 · How do PHQ-9 scores change over time?

**Scales · Code**

Verify the instrument version, respondent, score validity, language and mode of administration. Report the number of people and the score distribution in each window, followed by within-person change among those with paired scores. In the synthetic example, 3 of 12 people have paired scores. Their mean change is −3.67 points. This estimate describes those three people. Inferring the trajectory for the full cohort requires modeling how and when scores were observed [3,4].

## 11 · Are responses comparable across languages and versions?

**Scales · Protocol**

Compare scoring rules, item content and the direction of the scale. For a latent construct, prespecify the factor model and assess measurement invariance or differential item functioning. For test–retest reliability, select participants whose condition is stable and use a consistent interval. Identical coding and high internal consistency cannot establish measurement equivalence. Report versions separately unless the evidence supports a common scale.

## 12 · How should repeated measurements be analyzed?

**Statistics · Protocol**

Specify scheduled assessments and record actual assessment times. Choose a marginal model for the population mean or a mixed-effects model for individual trajectories. For ordinal items, check the proportional odds assumption or model the categories separately. Assess whether observation timing depends on earlier outcomes and reasons for visits. With irregular observation, consider modeling assessment intensity, fitting a joint model and conducting sensitivity analyses [4].

## 13 · Do outcomes differ between treatment strategies?

**Causal inference · Protocol**

Define a target trial with an active comparator, new users and a common time zero. The PHQ-9 protocol specifies the treatment overlap population, who survives to day 90 under each strategy, how repeat assessments occur and how to report mortality. A causal comparison in the intended population requires exchangeability, consistency and positivity. CohortMethod can support compatible components. Analyze the continuous score and selection into follow-up separately [5].

## 14 · Can questionnaire responses predict a future event?

**Prediction · Protocol**

Define the decision, prediction time and horizon. Include only features available at prediction time. Compare a clinical model with one that adds questionnaire responses in the same population. Check whether predictions can also be made for nonrespondents. Keep individuals separate across training and evaluation sets, test performance in a later period and validate at another site. Assess calibration, Brier score, AUROC, precision–recall performance for rare events and net benefit at prespecified thresholds. Use horizon-specific estimators that accommodate censoring. Consider PatientLevelPrediction for compatible binary prediction tasks [6].

## 15 · Is this a recurrence or a separate primary cancer?

**Oncology · Code**

Identify the primary tumor from registry data using the applicable multiple-primary rules. Distinguish recurrence after a disease-free interval from persistent disease, progression and a separate primary tumor. The Python module checks whether records already classified by the site link unambiguously to a tumor. Clinical classification of recurrence requires separate evidence. For a person with several tumors, retain general fatigue at the person level unless evidence supports attribution to a specific tumor [7].

## 16 · When was a symptom first reported during cancer treatment?

**Oncology · Code**

Record baseline severity, first dose date and the assessment schedule. The oncology example estimates the cumulative incidence by day 84 of the first PRO-CTCAE report meeting a prespecified symptom severity threshold. Death before the first qualifying report is a competing event. Use the Aalen–Johansen estimator for absolute risk. Estimating the unobserved time of symptom onset requires a different model. The Python example computes a point estimate from prepared synthetic data [7].

## 17 · Who enters a post-treatment survey?

**Oncology · Protocol**

Decide whether the target population includes everyone at diagnosis or only those alive at a specified landmark. For late entry, account for delayed entry into the risk set and assess whether entry depends on prognosis. Use an independent source to describe deaths before invitation. Respondent data alone cannot recover outcomes for people who died before the survey.

## 18 · How should results from several databases be combined?

**Network · Protocol**

Apply the same specifications at each site. Report the target population size, coverage, estimate, standard error and diagnostics. If populations differ, define a common population for standardization or present site-specific estimates. Consider meta-analysis for compatible estimands after assessing dependence between sources, heterogeneity and the number of sites. Keep conclusions separate for incompatible endpoints. Share only approved aggregate results.

## References

1. CDC, NCHS. NHANES. [Sample design](https://wwwn.cdc.gov/Nchs/Nhanes/tutorials/SampleDesign.aspx), [weights](https://wwwn.cdc.gov/nchs/nhanes/tutorials/weighting.aspx) and [variance estimation](https://wwwn.cdc.gov/nchs/nhanes/tutorials/varianceestimation.aspx).
2. Bossuyt PM, et al. STARD 2015. BMJ. 2015, 351, h5527. [doi 10.1136/bmj.h5527](https://doi.org/10.1136/bmj.h5527).
3. Kroenke K, Spitzer RL, Williams JB. The PHQ-9. J Gen Intern Med. 2001, 16, 606–13. [doi 10.1046/j.1525-1497.2001.016009606.x](https://doi.org/10.1046/j.1525-1497.2001.016009606.x).
4. Pullenayegum EM, Lim LS. Longitudinal data subject to irregular observation. Stat Methods Med Res. 2016, 25(6), 2992–3014. [doi 10.1177/0962280214536537](https://doi.org/10.1177/0962280214536537).
5. Hernán MA, Robins JM. Using big data to emulate a target trial. Am J Epidemiol. 2016, 183, 758–64. [doi 10.1093/aje/kwv254](https://doi.org/10.1093/aje/kwv254). [OHDSI CohortMethod](https://ohdsi.github.io/CohortMethod/).
6. Reps JM, et al. A standardized framework for patient-level prediction. J Am Med Inform Assoc. 2018, 25, 969–75. [doi 10.1093/jamia/ocy032](https://doi.org/10.1093/jamia/ocy032). [PatientLevelPrediction](https://ohdsi.github.io/PatientLevelPrediction/).
7. [NCI PRO-CTCAE](https://healthcaredelivery.cancer.gov/pro-ctcae/overview.html). Austin PC, Lee DS, Fine JP. Introduction to the analysis of survival data in the presence of competing risks. Circulation. 2016, 133, 601–9. [doi 10.1161/CIRCULATIONAHA.115.017719](https://doi.org/10.1161/CIRCULATIONAHA.115.017719).
