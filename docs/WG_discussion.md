# From questionnaire responses to reproducible OHDSI studies

**Discussion paper for the Survey and Vocabulary working groups**

18 December 2026 · Proposed pilot for network evaluation

## The decision before the working groups

Can two sites retrieve the same clinical meaning from differently worded questions, preserve the original responses and still use standard OHDSI analytics?

We propose **Option 1 as the default for collecting item-level evidence**, with a shared, versioned set of interpretation rules. Use **Option 2 selectively** when a stable, reusable concept captures the intended meaning and demonstrably improves a downstream task. For scored instruments, preserve the reported score and its provenance independently of whether item responses are available.

The Book of OHDSI describes mixed survey coding practices [1]. The July 2026 Survey Sub-Working Group proposal distinguishes standardized data collection instruments from psychometrically validated instruments. It describes storing a question–answer pair alongside a linked clinical fact when both serve a purpose [2]. This paper proposes a way to test those ideas. It does not establish an OMOP convention.

## Five ways to connect an answer with its meaning

The Vocabulary WG slides describe two primary options and three alternatives [3]. The effort estimates below are the presenters' expectations. The pilot would test them.

| Design | Where coordination occurs | Consequence for implementation |
|---|---|---|
| **Option 1** · Separate concepts | Map questions to questions and answers to answers. Reuse standards and consider new standard concepts for gaps. The question or a specific answer can point to an associated event. | Moderate ongoing curation. Ordinary individual mappings cannot by themselves express a rule conditional on both inputs. The ETL or study must interpret the pair. |
| **Option 2** · Precoordinated answer | One source answer includes the question's context. It can map directly to a clinical concept or use `Maps to` and `Maps to value` together. | A single code can simplify a query. The deck anticipates many more concepts and greater curation effort. Retain explicit negative responses even where no corresponding positive clinical fact exists. |
| **Alternative A** · Coordination via mappings | Keep the two concepts separate and use associated-event relationships from both to a shared target. | The slides anticipate less ETL work and the highest vocabulary effort. Specify how the two relationships must be combined and which responses qualify. |
| **Alternative B** · Coordination via a pair concept | Keep reusable inputs and link each to an intermediate, nonstandard pair. Map the pair to the required target fields. | This gives the combination an identity. Count the additional pairs and links. The slides suggest possible savings in concept growth and curation similar to Option 2. |
| **Alternative C** · Wide mapping table | A rule can inspect a question, value or range and populate multiple target fields including units, values, status or visit context. | The full proposal requires a CDM change and continued curation. A study can test a limited rule table in its own schema before proposing a shared structure. |

**A query identifies candidate records. An assertion states what those records support.** In one slide, an asthma question points to asthma. In another, the asthma answer supplies the disease under a generic history question. Neither path establishes the respondent's current disease by itself. In Alternative A, two independent edges to a target do not identify the intended pair if several questions and values share that target. A join can produce unintended combinations. Require an explicit grouping key or reviewed predicate over both inputs, including polarity, subject and recall period. An unconditional association from a generic “Yes” cannot establish asthma.

**Dual representation is a separate decision.** A site can store an item and a linked fact using existing standard concepts without creating a new concept for every response. A study can also derive a phenotype in its own schema without modifying clinical tables. In the pilot, retain the distinction between reported and clinically documented disease. Where the ETL already generates both representations, count their common source once and exclude the derived copy from independent validation.

Consider a revision that changes “currently” to “ever” and leaves the “Yes” and “No” response codes untouched. With Option 1, curators review the changed item and its interpretation rules. With Option 2, they also have to review each combined concept that carries the old time frame. Conversely, a single established code can simplify repeated cohort authoring across many studies. The pilot should measure maintenance effort and analyst effort separately.

### Case 1 · Asthma and the limits of equivalence

| Item | Recorded response | Interpretation for a current, self-reported asthma phenotype |
|---|---|---|
| Which conditions do you currently have? | Asthma selected | Positive if the respondent is reporting their own health |
| Do you currently have asthma? | Yes | Positive under the same respondent and time conditions |
| Do you currently have asthma? | No | Explicit negative for this administration |
| Which conditions do you currently have? | Diabetes selected | Asthma status unresolved unless the selection process establishes a complete list |
| Have you ever had asthma? | Yes | Lifetime history, current status unresolved |
| Has a doctor ever told you that you had any of these conditions? | Asthma selected | Self-report of a prior clinician diagnosis, no independent confirmation or onset date |
| Who in your family, including yourself, has had asthma? | Daughter | Family history concerning a daughter. The respondent's status is unresolved. |
| Does your child have asthma? | Yes | Statement about the child |
| Do you currently have asthma? | Declined | Response declined, current status unresolved |

The first two rows may identify the same people for a particular study. Their screening protocols and response processes can still yield different reporting rates. Retain the source branch so the study can stratify by instrument or exclude one branch in sensitivity analyses.

The slides illustrate mapping “Have you had asthma?” to a lifetime question. Verify that interpretation against instructions for the source instrument. If the recall period remains ambiguous, carry it as unspecified. An administration date anchors the report. It cannot supply the date of an earlier diagnosis.

### Case 2 · T1DX and a reused “Yes”

In the reviewed T1DX manual layer, five questions have a `Has Answer` link to `T1DX0185`, which maps to LOINC `LA33-6` [4]. They concern continuous glucose monitoring (CGM), connected pens, symptom recognition, transition planning and review of device data. These are vocabulary rows. They provide no patient counts.

Test two records from the same assessment. If `cgm_binary` is “No” and `connected_pen_binary` is “Yes”, a CGM-user query must return false and a connected-pen query true. Reverse both values and expect the reverse result. With an unknown CGM response, return indeterminate CGM status. Each device item concerns use as of the latest visit. Preserve that reference date where available and avoid inferring initiation or uninterrupted exposure. Resolve vocabulary and code against the site's release before constructing concept sets.

## Representation and linkage

Keep one identity for each administration, with person, instrument, version, respondent, subject, mode, time of completion, recall period and scheduled time point where known. Within it, retain the item path, repeated section, selected option, value type and original record key. A response may have several selected options. An assertion may depend on several responses. Store the links needed to recover each contributing record.

The v5.x pilot can read a parent `OBSERVATION` linked to items and scores as proposed in [2], or adapt a site's explicit administration identifier. `SURVEY_CONDUCT` appears in the v6.0 specification and is absent from the base v5.4 and v5.5 schemas [5–7]. If no reliable identifier exists, restrict analysis to independently interpretable records. Joining on person and date can combine two distinct administrations.

For the source answer, the slides use `value_source_concept_id` illustratively. CDM v5.5 names the field `value_as_source_concept_id`. In v5.4, preserve the source value in `value_source_value` and retain any additional source identifier in site provenance [5,6].

**Attach an associated event at the level that justifies the link.** A surgical encounter can explain why a postoperative item was asked. A selected medication can identify which exposure a follow-up response describes. A derived symptom episode can depend on the symptom, onset and duration together. Preserve these distinct roles, including the originating domain and record ID. Use one direction of a verified `FACT_RELATIONSHIP` pair for extraction [6]. Vocabulary edges describe permissible relationships. Evidence that an individual selected an answer must come from the person's records.

## Path into HADES

For coded responses in a single `OBSERVATION` row, Capr can express alternative entry events. The four inputs below represent independently reviewed concept sets [8].

```r
Capr::entry(
  Capr::observation(currentConditions, Capr::valueAsConceptSet(asthma)),
  Capr::observation(currentAsthma, Capr::valueAsConceptSet(yes)),
  primaryCriteriaLimit = "All"
)
```

Each branch binds its own question to its own value. Combining both questions in one set and both answers in another also permits the unintended combination “Which conditions?” plus “Yes”. The example assumes respondent and time constraints are already satisfied. Inspect generated SQL and compare actual entry dates.

For branching logic, repeated sections, conflicts or multi-item rules, resolve the evidence per administration first. Register the resulting cohort query with CohortGenerator [9]. Preserve a separate table of administrations and scores. A person with two forms on one date can have one cohort entry and two observations for analysis. Give repeated index records a unique `rowIdField` when extracting covariates through FeatureExtraction [10].

## Specify the estimand before selecting the analysis

**Characterization.** Estimate the proportion reporting current asthma among people giving a determinate answer at their first eligible administration. Select that administration before inspecting the answer. Report eligible, invited, started, completed, presented with the item and determinate counts separately where observed. Item exposure can precede form completion. If 30 of 80 determinate respondents report asthma among 100 eligible people, the observed proportion is 37.5%. Without assumptions about the remaining 20, the eligible-population proportion ranges from 30% to 50%, assuming all 80 reports are classified correctly. The quantity is self-report prevalence. Diagnosed disease requires a separately validated definition.

**Repeated patient-reported outcomes.** Select a reported score or subscale from `MEASUREMENT`, verify its version, range and direction, and retain actual assessment dates [2]. For an illustrative treatment-indexed analysis, choose the last valid baseline on days −30 through −1 and the nearest valid score to day 90 on days 76–104. Resolve equidistant dates in favor of the earlier date and review conflicting same-time scores. Report mean within-person change among matched pairs with uncertainty, alongside the number eligible and measured in each window. A difference between two cross-sectional means answers a different question. For multiple waves, specify the time trend and account for correlation within people. Keep incompatible scoring systems separate.

**Comparative effectiveness.** Define eligibility, treatment strategies, assignment time, follow-up, outcome, intercurrent events and causal contrast before extraction [11]. For example, estimate the difference in 90-day risk of a prespecified score deterioration under two initiation strategies. Align time zero with initiation in both groups. Requiring a future questionnaire at entry selects on a post-treatment event. Compare baseline balance, treatment overlap and response probabilities by arm. CohortMethod supports new-user comparisons and logistic, Poisson and Cox models [12]. A continuous repeated score requires a suitable longitudinal model. Specify separately how death affects the endpoint.

**Prediction.** Define the target cohort, prediction moment, outcome and horizon [13]. Predicting a recorded positive response combines the chance of responding with the chance of testing positive among responders. To predict underlying status, specify how unobserved outcomes will be addressed. Use information available at prediction time, keep each person's records in one split, and assess discrimination and calibration in a later period or another site.

**Missing data.** Separate structural skips, refusals, unknown answers, incomplete forms and absent follow-up. Compare respondents and nonrespondents using baseline variables. For a population-level estimate, prespecify assumptions supporting imputation or inverse probability of response weighting. Inspect extreme weights and effective sample size. Vary assumptions about unobserved scores in a sensitivity analysis [14]. Report an unavailable invitation denominator as unknown.

## A head-to-head pilot

1. **Freeze the comparison.** Use identical source snapshots, vocabulary releases, eligibility rules and time windows at two or more sites. Include a new instrument version and an existing precoordinated source. Compare direct pair queries, curated single-concept queries and the hybrid approach. On the same test records, simulate A with independent and grouped edges, B with an explicit pair ID and C with a typed rule table. Count missing mappings against coverage.
2. **Build an independent reference.** Two reviewers classify sampled original administrations, blinded to algorithm output. Resolve disagreements and retain indeterminate cases. Include negatives, nonresponses, proxy reports, reversed wording, multiselect items, same-day repeats and discordant outputs. Weight estimates for unequal sampling and cluster uncertainty by person. Validate the interpretation of the report separately from the clinical diagnosis.
3. **Measure consequences.** Compare coverage, sensitivity, positive predictive value, exact index-date agreement, changes in the study estimate and 95% confidence intervals by site and version. Report differences on the common resolvable subset and on the full eligible population. Track curator hours, new concepts, changed mappings, regression failures and query runtime after a version change.
4. **Set acceptance criteria before review.** Proposed engineering requirements are complete traceability of derived rows and zero unintended cross-person or cross-administration joins in the test suite. For this pilot, consider a two-percentage-point noninferiority margin for sensitivity and positive predictive value. Evaluate every method against the reviewers' classifications. For each alternative, subtract the direct pair method's performance from its own. Require both lower paired confidence bounds to exceed −2 points, plus study-specific absolute accuracy requirements. An imprecise result remains inconclusive. These margins require working-group approval and clinical justification.

At each site, retain record-level discrepancies locally. Share only approved aggregate results with disclosure controls. The working groups should agree on the minimum administration metadata, who maintains versioned interpretation rules, and what measured benefit warrants a new precoordinated concept. A successful pilot should identify which questions are answerable at each site and where the evidence remains insufficient.

## References

1. OHDSI. [Standardized Vocabularies, §5.4.6 Survey Coding](https://ohdsi.github.io/BookOfOhdsi-2ndEdition/representation/vocabularies.html). The Book of OHDSI. 2nd ed.
2. OHDSI CDM Survey Sub-Working Group. [Best practices for mapping standardized assessment instrument data to the OMOP Common Data Model](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789). Proposal v2.0. July 2026. §§2–4, 6.2, Appendix E. [Vocabulary WG discussion](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789).
3. OHDSI Vocabulary Working Group. Surveys in OHDSI Vocabularies [slides]. Slides 5–17. [Meeting materials](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789).
4. T1DX Manual Layer. Concept and relationship worksheets [working file]. Reviewed 18 December 2026. See the [public build procedure](https://github.com/OHDSI/Vocabulary-v5.0/blob/b85b61c66dd1582dc304ecd975e7d82a1b218e88/T1DX/manual_work/README.md).
5. OHDSI. [OMOP CDM v5.4](https://ohdsi.github.io/CommonDataModel/cdm54.html).
6. OHDSI. [OMOP CDM v5.5](https://ohdsi.github.io/CommonDataModel/cdm55.html).
7. OHDSI. [OMOP CDM v6.0](https://ohdsi.github.io/CommonDataModel/cdm60.html).
8. OHDSI. Capr. [Entry](https://ohdsi.github.io/Capr/reference/entry.html), [observation](https://ohdsi.github.io/Capr/reference/observation.html) and [valueAsConceptSet](https://ohdsi.github.io/Capr/reference/valueAsConceptSet.html).
9. Gilbert JP. [Using template cohorts](https://ohdsi.github.io/CohortGenerator/articles/UsingTemplateCohorts.html). CohortGenerator. 2026.
10. OHDSI. FeatureExtraction. [Get covariate information from the database](https://ohdsi.github.io/FeatureExtraction/reference/getDbCovariateData.html).
11. Hernán MA, Robins JM. Using big data to emulate a target trial when a randomized trial is not available. Am J Epidemiol. 2016, 183(8), 758–64. [doi 10.1093/aje/kwv254](https://doi.org/10.1093/aje/kwv254).
12. OHDSI. [CohortMethod](https://ohdsi.github.io/CohortMethod/). Version 6.0.3.
13. Reps JM, Schuemie MJ, Suchard MA, Ryan PB, Rijnbeek PR. Design and implementation of a standardized framework to generate and evaluate patient-level prediction models using observational healthcare data. J Am Med Inform Assoc. 2018, 25(8), 969–75. [doi 10.1093/jamia/ocy032](https://doi.org/10.1093/jamia/ocy032).
14. Bell ML, Fairclough DL. Practical and statistical issues in missing data for longitudinal patient-reported outcomes. Stat Methods Med Res. 2014, 23(5), 440–59. [doi 10.1177/0962280213476378](https://doi.org/10.1177/0962280213476378).
