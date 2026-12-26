# Designing observational studies with questionnaire data

**Survey2Evidence · Study design for the OHDSI network**

Preserve the original response, give investigators separate access to clinical records and specify in the protocol when to combine them. The same data can support several valid research questions. Each requires a defined population, a clear account of what constitutes evidence and a time at which that evidence must be available [1–3].

Survey2Evidence uses Python to run the study and a single shared SQL layer to define the evidence and cohorts. An optional R adapter connects the study to HADES. The design choices below are proposals for investigators to evaluate against their own data.

## What one “Yes” can establish

Maria reports that she currently has asthma. The site's extract, transform and load (ETL) process creates a `CONDITION_OCCURRENCE` record from her answer. A month earlier, a clinician independently documented asthma. There is **one person, three records and two sources of evidence**.

To describe respondents' answers, use Maria's original questionnaire item. To study independently documented diagnoses, use the clinician's record. A phenotype requiring both sources must trace the origin of each record. Counting the ETL-generated diagnosis as independent confirmation would let Maria's answer confirm itself.

Small changes in the question change the inference. If Maria reports that a doctor once diagnosed asthma, her current status remains uncertain. If the question concerns her daughter, the response contributes to family history. Even if Maria never returns the questionnaire, the clinician's record may still exist. Requiring a completed questionnaire therefore changes the study population.

## Eight decisions from protocol to network results

| Stage | Specify in advance | When to pause or narrow the analysis |
|---|---|---|
| 1. Research question | Target population, unit of analysis, time zero, outcome, horizon, comparison and estimand | The question conflates experiencing a symptom, reporting it and receiving a diagnosis. |
| 2. Data source | Who was eligible, invited, shown each item and able to respond, and which records can be linked | Without a sampling frame or defensible external information, restrict inference to respondents. |
| 3. Meaning | Instrument version, language, mode, person described, respondent, recall period, scale direction and permitted answers | The team cannot establish that two items measure the same construct. |
| 4. Evidence | Original question–answer pair, numeric result, derived assertion, clinical event and source links | A derived copy cannot be distinguished from independent corroboration. |
| 5. Cohorts | Common index, prior observation, reentry, exit and censoring rules | Entry depends on a response that will become available only after time zero. |
| 6. Validation | Data checks, implementation tests, independent clinical reference and performance across settings | The reference classification relies on the same evidence as the tested algorithm. |
| 7. Estimation | Primary analysis, precision, clustering, missing data, competing events and sensitivity analyses | A treatment strategy or outcome assessment has no support in an essential stratum. |
| 8. Network synthesis | Versioned study package, local outputs, disclosure review, source comparability and pooling criteria | Sites estimate different quantities, or overlap between patient populations cannot be addressed. |

## Connecting the data model to the analysis

**Identify the administration.** For item-level analysis, retain the person, instrument and version, administration ID, section repetition, item and selected option. Record separately who answered, whom the question concerned and when the result became available. Preserve every selection for multiselect items. The number of selections can exceed the number of people.

**Distinguish permitted answers from recorded choices.** A vocabulary relationship such as `Has Answer` identifies an allowed option. The person's event records the selection. In the reviewed T1DX manual layer, five questions share one source code for “Yes” [4]. Retain that code because the T1DX build expects native answer concepts. For a new local questionnaire without an independently maintained answer code, a form dictionary can bind the option directly to an appropriate Standard value. Check the vocabulary's build and quality rules before changing the endpoints of its relationships.

**Interpret the combination.** A “Yes” to “Have you stopped smoking?” carries a different implication from a “Yes” to “Do you currently smoke?” Version the rule that interprets each pair, including its polarity. For complex rules, specify how criteria are grouped, the operator, allowed values, units, time frame, type of evidence and target field. Changing “currently” to “ever” requires a new rule version.

**Choose the right evidence for the study.** One `OBSERVATION` or `MEASUREMENT` record with its value may suffice for a single-item analysis. A clinical phenotype may require validated events in other domains. When the ETL derives a clinical event from a response, verify that the response supports the interpretation and that the record preserves the appropriate date, provenance and link to the original. Survey2Evidence reads the clinical tables and writes derived assertions to a separate study table. Any decision to populate the clinical CDM belongs to the site's ETL process.

## One index date, four asthma phenotypes

The synthetic comparison cohort (ID 108) includes 12 people with 365 days of prior observation. The index date is selected independently of questionnaire completion. The four rules below apply to the same 12 people.

| Phenotype | Evidence required | Cohort ID | People |
|---|---|---:|---:|
| A | Self-report of current asthma on the index date | 107 | 3 |
| B | Independent asthma documentation on days −365 through −1 | 103 | 3 |
| C | Both A and B | 104 | 1 |
| D | A or B, including both | 105 | 5 |
| Additional subgroup | Explicit “No” at index and prior asthma documentation | 106 | 1 |

**A and B each include three people, but only one person belongs to both.** The person who answered “No” despite prior documentation may have had inactive disease at index. The records alone cannot resolve that possibility. People without a qualifying clinical record may also have asthma.

To estimate sensitivity and positive predictive value, use an independent reference, sample people who screen negative as well as positive and account for their probabilities of selection. The [phenotype validation protocol](Phenotype_validation.md) describes the review design.

## Medical history and oncology

| Evidence | Supported interpretation | What remains to be established |
|---|---|---|
| In 2026, a patient reports a myocardial infarction in 2017 | This account of the event became available in 2026. | Verify the source and precision of the event date. The response was unavailable for a prediction in 2024. |
| Childhood asthma reported to have resolved | A history of asthma with reported resolution. | Recurrence or current activity requires separate evidence. |
| Breast cancer in the patient's mother | Family history with a specified relationship. | The patient's own cancer status remains unknown from this response. |
| Two primary tumors | One person with two distinct tumors. | Establish which tumor each stage, treatment course and response concerns. |
| Liver metastasis from colorectal cancer | Secondary involvement of the liver when the origin is documented. | A primary liver cancer requires independent evidence. |
| Neuropathic symptoms reported after treatment | Patient-rated severity at an assessment. | Clinician grade, symptom onset and causal attribution require separate assessment. |

OMOP represents statements of personal or family history in `OBSERVATION` [1]. A study of a particular tumor also needs its identity, staging edition and the distinction between clinical, pathological and post-therapy classifications (cTNM, pTNM, ycTNM and ypTNM). Use information available at the relevant decision date. Repetition of a code for the same anatomical site cannot distinguish a new primary from persistent, progressive or recurrent disease [5]. See the [history rules](History_rules.md) and [oncology rules](Oncology_rules.md).

## How nonresponse changes the estimate

In a separate synthetic example, group membership is known before the survey for all 400 eligible people. The two groups are equally large and have different response rates.

| Group | Eligible | Respondents | Positive responses | Positive among respondents |
|---|---:|---:|---:|---:|
| A | 200 | 150 | 30 | 20% |
| B | 200 | 50 | 40 | 80% |
| Total | 400 | 200 | 70 | 35% |

Among respondents, **35%** reported a positive outcome (70 of 200). Standardizing to the eligible population gives equal weight to the two group-specific estimates. The result is **50%**, the average of 20% and 80%. This estimate assumes that within each group respondents represent nonrespondents with respect to the outcome. That assumption can fail if the unobserved outcome itself influences participation [6].

Suppose the binary outcome is defined for everyone and all observed answers are accurate. If none of the 200 nonrespondents were positive, 70 of 400 people would be positive. If all were positive, the count would be 270 of 400. The resulting **identification bounds are 17.5% to 67.5%**. A 95% confidence interval addresses sampling uncertainty under a specified model. A larger sample alone cannot eliminate selection bias.

## When the evidence supports a conclusion

1. **Plan for precision.** Prespecify one primary estimand and a clinically meaningful difference. Account for nonparticipation, effective sample size after weighting and within-site correlation. For multiple items, separate confirmatory hypotheses from exploratory analyses and prespecify the multiplicity adjustment.
2. **Audit the denominators.** Show selection by site, version and period. Report invitations, form completion, item response, score validity and repeat assessment separately. For items displayed conditionally, identify the population eligible to see each item.
3. **Investigate assessment timing.** If people return more often when symptoms worsen, accounting for within-person correlation alone cannot correct the resulting bias [7]. Specify how the analysis handles death and loss to follow-up.
4. **Test the assumptions.** Vary the evidence source, dates, choice among repeated records, window width and missing-data model. For causal comparisons, assess the plausibility of exchangeability, inspect overlap and covariate balance, and align eligibility, treatment assignment and follow-up [8].
5. **Agree on stopping rules.** If the data cannot identify the intended quantity, narrow the claim, redefine the population or report descriptive results. Before pooling site estimates, confirm a common estimand. Present site-specific results, quantify heterogeneity and repeat the synthesis after omitting each large site in turn.

## References

1. OHDSI. OMOP Common Data Model [v5.4](https://ohdsi.github.io/CommonDataModel/cdm54.html) and [v5.5](https://ohdsi.github.io/CommonDataModel/cdm55.html).
2. OHDSI CDM Survey Sub-Working Group. [Best practices for mapping standardized assessment instrument data to the OMOP Common Data Model](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789). Proposal v2.0. July 2026.
3. OHDSI. [Survey coding, §5.4.6](https://ohdsi.github.io/BookOfOhdsi-2ndEdition/representation/vocabularies.html). The Book of OHDSI. 2nd ed. [Vocabulary WG slides and discussion](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789).
4. OHDSI. [T1DX vocabulary build](https://github.com/OHDSI/Vocabulary-v5.0/tree/b85b61c66dd1582dc304ecd975e7d82a1b218e88/T1DX). Manual layer.
5. OHDSI Oncology WG. [NAACCR ETL](https://ohdsi.github.io/OncologyWG/naaccr.html). National Cancer Institute. [Solid Tumor Rules](https://seer.cancer.gov/tools/solidtumor/) and [PRO-CTCAE](https://healthcaredelivery.cancer.gov/pro-ctcae/overview.html).
6. Seaman SR, White IR. Review of inverse probability weighting for dealing with missing data. Stat Methods Med Res. 2013, 22(3), 278–95. [doi 10.1177/0962280210395740](https://doi.org/10.1177/0962280210395740).
7. Pullenayegum EM, Lim LS. Longitudinal data subject to irregular observation. A review of methods with a focus on visit processes, assumptions, and study design. Stat Methods Med Res. 2016, 25(6), 2992–3014. [doi 10.1177/0962280214536537](https://doi.org/10.1177/0962280214536537).
8. Hernán MA, Robins JM. Using big data to emulate a target trial when a randomized trial is not available. Am J Epidemiol. 2016, 183(8), 758–64. [doi 10.1093/aje/kwv254](https://doi.org/10.1093/aje/kwv254).
