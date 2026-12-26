# Validating a phenotype across questionnaires and clinical records

**Proposed protocol for a multisite adult asthma study**

The windows, inclusion criteria and sensitivity analyses below are study choices. Each site should document departures before examining validation results.

## 1. Decide which claim needs validation

A positive answer about current asthma, an asthma diagnosis recorded during the preceding year and clinically active asthma at the index date are three different observations. The study needs a reference for each claim.

| Question | Unit and reference | Main result |
|---|---|---|
| Did the pipeline reproduce the response? | One item within an administration, compared with the original instrument, version, respondent, selected options and skip path | Agreement for each response state, including missing states, and frequency of errors in polarity, subject and recall period |
| Did the clinical query retrieve the intended documentation? | One qualifying source entry traced through the ETL, source type, status and date, with a sample of missed entries from the source | Retrieval sensitivity and positive predictive value for independent documentation |
| Does a rule identify current asthma? | One eligible person at a fixed date, assessed independently of the tested rules | Clinical performance, uncertainty and fraction that cannot be classified |

For the first question, a faithful extraction of an inaccurate self-report is a success. For the third, the same report can be a false positive. A site without independent clinical evidence can still validate the first two claims. Publish the scope of validation with the phenotype [1,2].

## 2. Freeze the denominator and the evidence available at entry

For the proposed validation cohort, select the first prespecified eligible outpatient assessment opportunity per adult during the recruitment period, whether a questionnaire was completed or not. Set **t** to that date. Require the index and all 365 preceding days within one observation period, plus a documented source capable of capturing diagnoses during that interval. Check gaps, source outages and out-of-network care. Requiring an encounter selects care users. Describe them as the target population.

Use the end of day **t** as the information cutoff for this descriptive study. Maintain the dates of assessment, availability and the reported event separately. Use a preceding-day cutoff for predictors if within-day order is unknown. Baseline definitions for a treatment study must be determined by treatment initiation. An answer obtained later cannot be assigned back to that date.

| Rule | Computable definition | Meaning of a positive classification |
|---|---|---|
| A | At t, an eligible self-response states current asthma through a qualified positive pair, selected asthma on a current-disease list, or a reviewed equivalent single code. Resolve repeated records by lineage. Quarantine conflicting answers. | Self-reported current asthma |
| B | At least one qualifying asthma diagnosis in CONDITION_OCCURRENCE on days −365 through −1 from an approved independent clinical source. Require a reviewed concept set, qualifying status and verified provenance. | Documented asthma in the preceding year |
| C | A positive and B positive at the same index | Evidence from both routes |
| D | A positive or B positive at the same index | Evidence from either route |

Freeze concept IDs, reviewed descendants and exclusions, source-type and status lists, vocabulary release and versioned question rules. A stricter B sensitivity analysis requires two qualifying dates at least 30 days apart within the same lookback. This selects people with more opportunities for documentation. Do not import validation estimates from another database [3].

**Keep the full cross-tabulation.** A can be positive, explicitly negative, unknown, declined, structurally skipped, missing, ineligible or conflicting. An unselected answer is negative only if the instrument's response contract establishes this. B distinguishes qualifying documentation, no qualifying record during adequate capture and inadequate capture. Preserve each reason in the local audit. A clinical record generated from the answer, its copied problem-list entry and a mapped source duplicate all share one evidence origin. A different concept, table or date alone cannot establish independence. Exclude unverified origins from B and quantify the effect of allowing them.

| Pattern | Investigate before classifying an error |
|---|---|
| A positive, B without documentation | Recent onset, outside care, no relevant encounter, coding loss |
| A explicitly negative, B positive | Resolved disease, differences in wording, a historical code, an erroneous diagnosis |
| A absent, B positive | Questionnaire availability, language, nonresponse or a failed join |
| A explicitly negative, B without documentation | Possible comparison group after validation. Neither source excludes undiagnosed disease. |

False discordance can arise from the anchors alone. A person diagnosed today can truthfully answer yes while B excludes today's encounter. Separately test inclusion of independently verified day-zero records. Report how many classifications change. Never equate an “ever” question, a clinician-told history or disease in a relative with a current personal condition.

## 3. Choose the study clock

For cross-sectional characterization, report A positives divided by known responses, response coverage among eligible people and B, C and D yields in the eligible population. Label the latter as **detection yields**. Count people who were not classifiable separately. A useful comparison is the number of additional adjudicated cases detected by D versus B per 1,000 eligible people, alongside additional false positives.

For repeated assessments, keep a separate row for each administration. For person-level analyses define landmarks prospectively, use only data available by each landmark and account for within-person dependence. A change from no to yes establishes an interval between reports of different status. It cannot establish a precise clinical onset. A blank form does not close an episode. For first recorded diagnosis, use the qualifying record date and a defined history free of such records. Report sensitivity to lookback length.

For prospective outcomes, start follow-up after baseline evidence is fixed. If the algorithm requires a second diagnosis, enter at confirmation or use a prespecified time-varying state. Backdating confirmed cases to the first code selects survivors who remained observable until confirmation. Exclude questionnaire-derived copies from outcomes that require independent clinical events. Compare subsequent observation intensity by arm to assess differential ascertainment.

## 4. Obtain an independent reference

Before inspection, register a clinical adjudication manual with criteria for current, resolved, absent and indeterminate disease at t. For adults, seek independent clinical history, evidence of variable airflow limitation and a clinician's assessment of whether disease remains active. Account for established asthma controlled on treatment, alternative diagnoses and availability of testing [4]. Do not require every participant to have received a test ordered primarily when asthma is suspected.

Two trained reviewers independently examine a standardized record packet for a common period ending at t. Mask survey answers, candidate membership, sampling stratum, derived records and the structured codes under evaluation. Remove copied survey text. Record any unavoidable overlap with the reference. Resolve conflicts through a third reviewer. Report agreement before reconciliation and reasons for uncertainty. When insufficient evidence remains, retain an indeterminate label. If feasible, arrange a separate prospective clinical assessment in a probability sample. Specify the permitted delay and how interval changes are handled [1].

Within each site, randomly sample people from the cross-classified A and B strata, oversampling discordant and uncommon patterns. Include double negatives and people with no usable survey. Retain nonzero sampling probabilities in every target stratum. Restrict access to identifiable validation material to the local team. Reviewing positives alone leaves sensitivity unidentified [5].

## 5. Estimate accuracy and uncertainty

For each rule, distinguish two questions.

- **Clinical classification accuracy** uses people whose algorithm and reference both resolve to positive or negative. For C and D, apply three-valued logic. For example, D is positive if either component is positive and remains unresolved when neither is positive and one is unknown. Report coverage and evaluate all rules again on their common classifiable subset.
- **Operational case finding** assigns a detection flag to everyone eligible. Only positive classifications trigger detection. Unresolved records count as undetected for estimating missed cases. This does not relabel patients as disease-free. Estimate the proportion of adjudicated cases detected and the proportion of detections confirmed.

For this operational definition, a B nontrigger under adequate capture means no qualifying documentation. For classification analyses, define B negative as that same nontrigger and state that its clinical validity is being tested. A survey nonresponse remains unresolved.

In stratum h with N_h eligible and n_h sampled, set w_i = N_h / n_h for simple random sampling within strata. With complete verification, estimate each cell of the population table by summing weights over reviewed records in that cell [5,6].

| Estimate | Ratio of weighted cell totals |
|---|---|
| Sensitivity | TP / (TP + FN) |
| Specificity | TN / (TN + FP) |
| Positive predictive value | TP / (TP + FP) |
| Negative predictive value | TN / (TN + FN) |

Use design-based linearization or replicate weights respecting strata, clusters and finite sampling fractions. For paired differences, recompute all algorithms in the same replicates. Report 95% confidence intervals, unweighted reviewed counts, weighted denominators and undefined ratios. A zero denominator provides no estimate. For a probability-sampled source survey, multiply selection probabilities across stages and retain its original design when targeting the source population. Do not apply response weights twice.

If verification is incomplete, report which strata lost records. Under conditional exchangeability of verification and positivity, multiply the sampling weights by the inverse estimated probability of obtaining a definitive reference conditional on observed predictors. Refit that model in replicates. Show the effect of adverse assignments of unresolved disease by detection status. If an entire stratum lacks verification, full-population accuracy requires additional assumptions.

**Precision illustration.** For simple random sampling, the approximate denominator is 1.96² × p × (1 − p) / 0.05². A positive predictive value near 85% requires 196 algorithm positives. Sensitivity near 80% requires 246 reference cases [7]. These denominators overlap. Plan the actual review by simulating stratum prevalence, allocation, clustering and unresolved reviews until the prespecified precision for the primary metric and paired contrast is achieved.

## 6. Transfer the phenotype responsibly

Use CohortDiagnostics to examine temporal patterns, concept coverage where supported, utilization and cohort overlap [8]. PheValuator estimates performance against a probabilistic reference [9]. Audit predictor leakage from the survey, its derived events and outcome proxies. Model-based agreement alone cannot validate the truth of a response or establish clinical accuracy in an unverified subgroup.

Repeat the reasoning for T1DX. Recorded CGM use at a visit (`cgm_binary`), a device supply record and percentage of time used over two weeks (`cgm_use_perc`) measure distinct constructs [10]. Verify acquisition against dispensing information and use against independently linked device data where available. A derived device event and the originating answer cannot corroborate each other.

Release results by site, instrument version, respondent type and clinical capture intensity. Prespecify acceptable missed cases and false detections for the intended study. Repeat the primary analysis under alternative definitions and plausible differential errors. If the conclusion changes, report that dependence. Reserve an external site or later period for validation after the rules are frozen.

## References

1. Bossuyt PM, Reitsma JB, Bruns DE, et al. STARD 2015. BMJ. 2015;351:h5527. [doi 10.1136/bmj.h5527](https://doi.org/10.1136/bmj.h5527).
2. Benchimol EI, Smeeth L, Guttmann A, et al. The RECORD statement. PLoS Med. 2015;12:e1001885. [doi 10.1371/journal.pmed.1001885](https://doi.org/10.1371/journal.pmed.1001885).
3. Nissen F, Morales DR, Mullerova H, et al. Validation of asthma recording in the Clinical Practice Research Datalink. BMJ Open. 2017;7:e017474. [doi 10.1136/bmjopen-2017-017474](https://doi.org/10.1136/bmjopen-2017-017474).
4. Louis R, Satia I, Ojanguren I, et al. European Respiratory Society guidelines for the diagnosis of asthma in adults. Eur Respir J. 2022;60:2101585. [doi 10.1183/13993003.01585-2021](https://doi.org/10.1183/13993003.01585-2021).
5. Kohn MA. Studies of diagnostic test accuracy. Partial verification bias and test result-based sampling. J Clin Epidemiol. 2022;145:179–82. [doi 10.1016/j.jclinepi.2022.01.022](https://doi.org/10.1016/j.jclinepi.2022.01.022).
6. Lumley T. Analysis of complex survey samples. J Stat Softw. 2004;9(8). [doi 10.18637/jss.v009.i08](https://doi.org/10.18637/jss.v009.i08).
7. Buderer NM. Incorporating the prevalence of disease into the sample size calculation for sensitivity and specificity. Acad Emerg Med. 1996;3:895–900. [doi 10.1111/j.1553-2712.1996.tb03538.x](https://doi.org/10.1111/j.1553-2712.1996.tb03538.x).
8. OHDSI. [What is Cohort Diagnostics?](https://ohdsi.github.io/CohortDiagnostics/articles/WhatIsCohortDiagnostics.html).
9. Swerdel JN, Schuemie M, Murray G, Ryan PB. PheValuator 2.0. J Biomed Inform. 2022;135:104177. [doi 10.1016/j.jbi.2022.104177](https://doi.org/10.1016/j.jbi.2022.104177).
10. OHDSI. T1DX manual concept layer. See also the [versioned build procedure](https://github.com/OHDSI/Vocabulary-v5.0/blob/b85b61c66dd1582dc304ecd975e7d82a1b218e88/T1DX/manual_work/README.md).
