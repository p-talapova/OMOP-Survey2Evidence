# Oncology rules for questionnaire studies in OMOP

**Methods addendum for network protocols** · Proposed analysis rules and one worked design. The example has no patient results.

An oncology survey can describe a person, a particular primary tumor, a treatment course or a symptom experienced across treatments. Define the unit of inference before linking records. A patient with two primary tumors who reports fatigue has contributed one symptom report. Assigning it to both tumors would create two observations and imply an attribution the patient may never have made.

## What the registry and CDM establish

**Tumor identity.** In a central registry providing the NAACCR identifiers, Patient ID Number (item 20) together with Tumor Record Number (item 60) identifies the tumor over time. Namespace the pair by registry. The tumor record number reflects creation order. Sequence Number–Central (item 380) describes lifetime ordering of reportable neoplasms and can change as the registry learns of another primary. Date of Diagnosis (item 390) refers to the initial diagnosis of the reported tumor [1,2]. Preserve source version, date precision and correction history. A hospital accession alone can cover several primaries [3].

**Clinical representation.** The OHDSI Oncology WG NAACCR ETL describes using ICD-O-3 site and histology to populate CONDITION_OCCURRENCE and a disease episode. It represents staging and prognostic factors through MEASUREMENT modifiers. Treatment events may populate PROCEDURE_OCCURRENCE or DRUG_EXPOSURE and contribute to regimen episodes [4]. Check which components a site actually implements. A registry abstraction, a billing record and a disease episode may describe the same cancer.

| Link in CDM v5.4 and v5.5 [5,6] | Validation before analysis |
|---|---|
| `MEASUREMENT.measurement_event_id` with `meas_event_field_concept_id` | Resolve the field concept to the correct table and primary key. Verify that the modifier points to the intended diagnosis, procedure or episode and belongs to the same person. |
| `EPISODE_EVENT.episode_id`, `event_id` and `episode_event_field_concept_id` | Resolve each supporting event by its typed key. Check the episode's person, dates, type and object. A numeric ID may occur in multiple tables. |
| `EPISODE.episode_parent_id` | Inspect the site's nesting convention before inferring a treatment course or disease phase. Exclude cycles and cross-person parents. |

When older extension examples differ, use the installed CDM schema and current field definitions [5–7]. A modifier copied to a condition and its episode is one piece of evidence if both came from the same source record.

## Proposed rules for linking surveys

Keep a local crosswalk from registry tumor to OMOP diagnosis and episode IDs. Link an administration to a specific tumor or treatment only through an explicit source reference or a validated attribution algorithm. Store the link's basis and confidence. If attribution is ambiguous, retain the report for person-level analyses. Exclude it from tumor-specific analyses and quantify exclusions. Never resolve competing primaries solely by the nearest diagnosis date.

| Evidence | Permitted interpretation |
|---|---|
| Self-report of a previous cancer diagnosis | Personal history as reported. Verify site and date before assigning a registry primary. Current activity remains unknown. |
| Family member with cancer | Family history with relationship and site where known. This supplies no personal cancer diagnosis. |
| New tumor in the same organ | Apply the registry's site-specific multiple-primary rules for the diagnosis year. Check histology, laterality and chronology. A fixed washout across sites cannot determine a new primary [8]. |
| Documented metastatic lesion | Link to the known primary when supported. For example, a liver metastasis from colon cancer does not establish a liver primary. Preserve uncertainty about origin. |
| Report that cancer returned | Candidate recurrence. Seek evidence of a disease-free interval and subsequent return, and distinguish persistent disease, progression and a separate primary. Maintain patient-reported and adjudicated endpoints separately. |

**Stage has a time and a basis.** Retain cancer site, staging system, edition, group, individual TNM components, assessment date and date the information became available. NAACCR distinguishes clinical, pathological, post-therapy clinical and post-therapy pathological classifications [9]. At a neoadjuvant treatment decision use available pretreatment clinical information. At adjuvant initiation following upfront surgery use the pathological stage if available. Keep `yp` after neoadjuvant therapy distinct from `p`. Preserve original stage at diagnosis when metastatic progression occurs later. Never use a later registry update as a predictor unless the underlying evidence was available at prediction time.

**Symptoms and scores.** Preserve respondent, instrument, version, language, administration time, recall window, scheduled time point, actual cycle and dose dates. Adult PRO-CTCAE uses a seven-day recall. Retain each applicable attribute separately, such as severity and interference. Pair patient scores with clinician CTCAE assessments for the corresponding period and record the CTCAE version [10,11]. A patient severity score of 3 is not a clinician grade 3. Neither establishes drug causation. For EORTC QLQ-C30, preserve the named scale and scoring manual. Higher functioning and global health scores indicate better status, whereas higher symptom scores indicate greater burden [12]. Predefine scale-specific change thresholds and missing-item rules.

## Worked design · Sensory symptoms after adjuvant oxaliplatin

**Question.** Among adults beginning adjuvant oxaliplatin for resected stage III colon adenocarcinoma [13], what proportion have a first recorded report of at least moderate numbness or tingling of the hands or feet within 84 days, before death?

**Population and time zero.** Select each person's first eligible administration of oxaliplatin linked to a documented adjuvant course for the index tumor. Require upfront resection, pathological stage III available before treatment, no prior systemic treatment for that tumor, no documented distant metastasis or recurrence at initiation, and no recorded oxaliplatin in 365 days of observable baseline. Restrict to practices routinely offering weekly adult PRO-CTCAE monitoring independent of symptoms. Require a valid severity score of 0 or 1 at the last assessment in days −7 to −1. Count eligible initiators excluded for missing or higher baseline scores. Day 0 is the first administered dose. Future cycles, survival and questionnaire completion cannot determine entry.

**Outcome and estimand.** Use the first valid post-dose severity score ≥2 on days 1–84. This is a study threshold. Let $T_R$ be its actual report day and $T_D$ death day. Estimate $P(T_R \leq 84, T_R < T_D)$ under each site's observed monitoring practice. Resolve same-day ties by timestamps when available, otherwise prioritize death and reverse this rule in sensitivity analysis. Retain dose reductions, treatment discontinuation, progression and switches during follow-up. The endpoint measures documented symptom reporting, with no claim of incident nerve damage or an oxaliplatin effect.

**Analysis.** Estimate cumulative incidence using Aalen–Johansen with death as a competing event [14]. Report day-28, day-56 and day-84 risks, competing deaths, risk sets and 95% intervals from person-level bootstrap resampling within site. Censor at documented loss of ascertainment or the administrative cutoff. A missed form leaves the person under observation if the system can still capture later reports. Assess informative loss using inverse probability of retention weights based on prior symptoms, visits, hospitalizations and treatment history. Exclude sites without reliable vital status from this estimand.

**Observation and survivorship.** Tabulate weekly survivors, invitations, responses, valid scores and unscheduled reports. Compare baseline neuropathy, diabetes, age, performance status and access to electronic reporting by participation. Repeat using scheduled assessments only and excluding first-week reports whose recall overlaps baseline. For a separate survivor survey starting months after diagnosis, use delayed entry when appropriate and describe who survived to recruitment. Mortality before recruitment cannot be recovered from respondents alone.

**Timing sensitivity.** Report date is observable. Symptom onset may precede it, and brief episodes can be missed between recall windows. For an independently adjudicated persistent event, the last confirmed negative and first positive can bound onset. A latent-onset analysis then needs an interval-censored competing-risk approach and assumptions about assessment timing. Intermittent symptoms may violate that bracketing assumption. Avoid replacing onset by an arbitrary midpoint.

**HADES boundary.** Use a person-level entry cohort for CohortGenerator and baseline FeatureExtraction. Keep a separate table of tumor keys, administrations, links, assessments and risk intervals. Perform the competing-risk and observation-process analyses in a validated study module. Release only disclosure-reviewed aggregates with site-specific monitoring coverage.

## References

1. NAACCR. Data Dictionary. [Tumor Record Number, v26](https://apps.naaccr.org/data-dictionary/data-dictionary/version=26/data-item-view/item-number=60/).
2. NAACCR. Data Dictionary v25. [Sequence Number–Central](https://apps.naaccr.org/data-dictionary/data-dictionary/version=25/data-item-view/item-number=380/) and [Date of Diagnosis](https://apps.naaccr.org/data-dictionary/data-dictionary/version=25/data-item-view/item-number=390/).
3. NAACCR. Data Dictionary v24. [Accession Number–Hosp](https://apps.naaccr.org/data-dictionary/data-dictionary/version=24/data-item-view/item-number=550/).
4. OHDSI Oncology WG. [NAACCR tumor registry ETL](https://ohdsi.github.io/OncologyWG/naaccr.html).
5. OHDSI. [OMOP CDM v5.4](https://ohdsi.github.io/CommonDataModel/cdm54.html).
6. OHDSI. [OMOP CDM v5.5](https://ohdsi.github.io/CommonDataModel/cdm55.html).
7. OHDSI Oncology WG. [Oncology conventions](https://ohdsi.github.io/OncologyWG/conventions.html) and [Oncology model](https://ohdsi.github.io/OncologyWG/model.html).
8. National Cancer Institute. [SEER Solid Tumor Rules](https://seer.cancer.gov/tools/solidtumor/). [2026.1 update](https://seer.cancer.gov/tools/solidtumor/STM_2026.1_update.pdf), p. 11.
9. NAACCR. Data Dictionary. [Post-therapy pathological stage group](https://apps.naaccr.org/data-dictionary/data-dictionary/version=25/data-item-view/item-number=1024/) and [post-therapy clinical stage group](https://apps.naaccr.org/data-dictionary/data-dictionary/version=27/data-item-view/item-number=1067/).
10. National Cancer Institute. [PRO-CTCAE overview](https://healthcaredelivery.cancer.gov/pro-ctcae/overview.html) and [adult item library](https://healthcaredelivery.cancer.gov/pro-ctcae/instruments/pro-ctcae/pro-ctcae_english.pdf), p. 8.
11. Dueck AC, Mendoza TR, Mitchell SA, Reeve BB, Castro KM, Rogak LJ, et al. Validity and reliability of the US National Cancer Institute's Patient-Reported Outcomes version of the Common Terminology Criteria for Adverse Events. JAMA Oncol. 2015, 1(8), 1051–9. [doi 10.1001/jamaoncol.2015.2639](https://doi.org/10.1001/jamaoncol.2015.2639).
12. EORTC Quality of Life Group. [QLQ-C30 scoring manual](https://qol.eortc.org/app/uploads/sites/2/2018/02/SCmanual.pdf).
13. Grothey A, Sobrero AF, Shields AF, Yoshino T, Paul J, Taieb J, et al. Duration of adjuvant chemotherapy for stage III colon cancer. N Engl J Med. 2018, 378(13), 1177–88. [doi 10.1056/NEJMoa1713709](https://doi.org/10.1056/NEJMoa1713709).
14. Austin PC, Lee DS, Fine JP. Introduction to the analysis of survival data in the presence of competing risks. Circulation. 2016, 133(6), 601–9. [doi 10.1161/CIRCULATIONAHA.115.017719](https://doi.org/10.1161/CIRCULATIONAHA.115.017719).
