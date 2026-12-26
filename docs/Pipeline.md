# Survey2Evidence study pipeline

**A proposed workflow for OHDSI observational studies using surveys, questionnaires and patient-reported outcomes.**

Start with the research question and the population it concerns. One study might ask which response a participant selected. Another might ask whether the participant experienced an independently documented event. These questions can use the same source data and still require different denominators, time anchors and validation.

## From source evidence to study results

```mermaid
flowchart TD
    P["Protocol and target population"] --> I["Index and observation window"]
    I --> Q["Administration and response log"]
    I --> E["Clinical event tables"]
    Q --> A["Item and answer"]
    Q --> S["Reported score"]
    A --> M["Contextual rule"]
    M --> D["Survey-derived assertion"]
    E --> L["Trace event origin"]
    L --> D
    L --> B["Independent documentation"]
    B --> F["Phenotype definition"]
    D --> F
    S --> F
    F --> C["Cohort and validation"]
    S --> T["Longitudinal scores"]
    A --> R["Item-level estimates"]
    C --> X["Study analysis"]
    T --> X
    R --> X
    X --> V["Sensitivity and network review"]
```

A patient-level clinical event derived from the survey belongs to the same evidence source as the original answer. For a claim of independent support, follow the event back to an unrelated source. Keep records of unresolved origin available for review.

## Choose the analytical unit

| Research question | Unit and time origin | Primary output | Essential check |
|---|---|---|---|
| Which options did respondents select? | Applicable item within a versioned administration | Frequencies among shown items or valid responses | Handle multiselect, repeat groups and branching |
| Is a participant using CGM? | Person at a prespecified registry visit | Positive among known, coverage, uncertainty bounds | Match the selected value to the correct question |
| Does the record support current asthma? | Person at the index date | Separate self-report, documentation, intersection and union cohorts | Exclude derived copies from independent evidence |
| Did cancer recur? | Person and verified primary tumor, after the appropriate disease-free landmark | Adjudicated recurrence or a separate reported recurrence | Establish tumor identity, phase, date precision and competing events |
| How did symptoms change? | Person, instrument and assessment time | Paired descriptive change or a trajectory at prespecified times | Explain who was assessed and why assessments occurred |
| How would an outcome differ under treatment strategies? | Eligible treatment initiator at a common time zero | Prespecified population contrast | Diagnose confounding, selection, overlap and mortality |

## What each software layer owns

**Python** selects the profile, validates settings, runs the study, generates the manifest and supports focused statistical analyses. The notebook can inspect synthetic results without a database.

**PostgreSQL** resolves the original items and approved mappings, preserves event provenance, applies temporal rules, and materializes the cohort and supporting tables. Site runs retain individual records in the site's database. Cohort IDs connect study definitions to the four-column output.

**HADES through R** is an explicit downstream option. Its adapter registers SQL definitions with CohortGenerator, generates a separate cohort table and checks equality with the prepared candidates. CohortDiagnostics and FeatureExtraction can be used selectively with a complete CDM. The study protocols specify additional analyses that require their own implementation and validation [1–3].

## Decision before release

Require a traceable numerator, an appropriate denominator, a justified time origin, a valid measurement process and an uncertainty estimate that reflects the design. If a site lacks invitations, restrict claims about response rates. If event lineage is unknown, withhold claims of independent corroboration. If outcome capture differs across sites, explain those differences before pooling estimates. Review all aggregate outputs for disclosure risk.

## References

1. OHDSI. [OMOP Common Data Model](https://ohdsi.github.io/CommonDataModel/). [Survey coding conventions](https://ohdsi.github.io/BookOfOhdsi-2ndEdition/representation/vocabularies.html).
2. OHDSI. [Health Analytics Data-to-Evidence Suite](https://ohdsi.github.io/Hades/). [Using template cohorts](https://ohdsi.github.io/CohortGenerator/articles/UsingTemplateCohorts.html).
3. OHDSI. [CohortDiagnostics](https://ohdsi.github.io/CohortDiagnostics/reference/executeDiagnostics.html). [FeatureExtraction](https://ohdsi.github.io/FeatureExtraction/reference/createCohortBasedCovariateSettings.html).
