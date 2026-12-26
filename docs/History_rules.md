# History, current status and incident events

**Proposed study rules for Survey and Questionnaire data**

A report collected in 2026 about a myocardial infarction in 2017 can establish personal history known in 2026. The same report cannot show that the person was observed in 2017, that the infarction happened during a later study, or that a 2024 treatment decision used this information.

## 1. Identify what the source actually asserts

OMOP CDM v5.4 and v5.5 place family history and diagnoses expressed as “history of” in **OBSERVATION**. A separately documented diagnosis at the time it occurred can have its own **CONDITION_OCCURRENCE** row. An exact date on a history question alone does not change its provenance. Preserve the original answer even if a site has also derived an event [1,2].

The following distinctions are proposed analytic rules. They apply equally to separate questions and answers, precoordinated codes and materialized facts.

| Source statement | Retain as evidence | Permitted study use |
|---|---|---|
| “I have asthma now” | Current personal status at assessment | Cross-sectional self-report. Define a validity window before carrying this forward. |
| “I have had asthma” | Personal lifetime history through assessment | Ever-positive criterion. Current activity and first onset remain unresolved. |
| “A doctor once told me I had asthma” | Report of a clinician diagnosis | Distinct from independent clinician documentation. The date told may differ from onset. |
| “I had childhood asthma and it resolved” | Past condition with explicit resolution | Positive history. Treat as inactive only for the stated period, allowing later recurrence. |
| “My daughter has asthma” | Family history with daughter as the affected relative | Family risk variable. It supplies no personal asthma event. |
| “I used to smoke” | Former use as of assessment | Prior exposure. Preserve start, stop, intensity and uncertainty separately. A risk factor alone supplies no disease diagnosis. |
| “No asthma in the last year” | Explicit negative within the stated interval | Use only within that scope. The answer leaves earlier disease possible. |
| “Never diagnosed” | Negative history of diagnosis as reported | Undiagnosed disease remains possible. Keep refusal, uncertainty and an unasked question distinct. |

**Respondent and subject are separate.** A parent answering for an enrolled child can describe that child's personal history. A parent describing a daughter on the parent's own family questionnaire supplies family history. Keep relationship, respondent role and reference person. Never create a relative's patient record from a selection.

For a multiselect list including “self”, “mother” and “daughter”, retain one selection per affected role in the same administration and repeated section. If both self and daughter are selected, derive two assertions. “None” applies only to the relatives and conditions covered by that prompt. “None” combined with a positive selection requires review. An unselected relative's status is unknown unless the instrument guarantees a complete negative response. A later “no current asthma” is compatible with “ever asthma”. A later “never asthma” contradicts a previous lifetime positive. Preserve both until a documented correction resolves the discrepancy.

## 2. Keep three dates and one source chain

1. **Assessment** records when the answer was obtained. In a survey this normally supplies `observation_date` [1,2].
2. **Availability** records when the investigator's intended decision process could first use the evidence. Keep revisions and their timestamps. If availability is unknown, document a justified proxy and assess sensitivity to reporting delay. Exclude records with unverifiable ordering from strict prospective predictions.
3. **Event time** records the date or bounds of the reported occurrence. Identify whether these refer to symptoms, diagnosis, treatment, admission or resolution. CDM v5.5 provides `OBSERVATION.value_as_date` for a date-valued result. For v5.4 or partial dates retain precision and bounds in study metadata [1,2].

Link every derived history to the administration, item, selected answer, repeated section and typed source event ID. Record the rule version, the person affected and the source of the clinical meaning. A disease can appear in the question, the answer or the combination. Link any derived clinical row to the same origin. Count corroboration only from a separate evidence source.

**Inspect local ETL dates.** OMOP General Conventions describe placing pre-observation medical history at the first observation-period start [3]. That administrative anchor establishes neither onset nor first availability. Flag such rows separately. Never extend observable person-time back to a recalled event.

| Precision | Proposed handling |
|---|---|
| Exact event day | Retain the reported day and check birth, assessment and other temporal constraints. Use it for a dated self-reported outcome only if the protocol allows that source. |
| Year or month | Keep the first and last possible days, constrained by known dates. Avoid artificial January 1 events. |
| Age in completed years | With exact birth date, use the interval from that birthday to the day before the next. Widen bounds for imprecise birth dates or approximate ages. |
| “Within the last ten years” | Anchor bounds to the assessment and instrument wording. A positive establishes at least one event, leaving exact timing and multiplicity open. |
| Unknown date | Retain the history flag and any known upper bound. Do not assign an onset day. |

For a single occurrence with possible dates [L,U], classify it as definitely inside a window if the entire interval lies inside, outside if disjoint, and uncertain otherwise. A contradiction such as onset after assessment needs reconciliation.

## 3. Apply rules according to the estimand

**Baseline and incidence.** Freeze evidence available before index t. At day resolution, use data through t−1 unless ordering is verified. A first recorded diagnosis after a 365-day clean interval and a first-ever disease are separate endpoints. For the former, require continuous outcome capture and exclude qualifying prior records in the specified interval. A remote personal history can coexist with a first record after washout. For the latter, exclude known personal lifetime positives, including resolved disease, and disclose how uncertain histories affect eligibility. Family history alone never excludes a person from first personal onset. Report results under alternative lookbacks and with uncertain histories included and excluded [4].

**Retrospective ascertainment.** An answer after t about an earlier event can support a separately defined retrospective analysis. Using it to alter prospective baseline eligibility selects people who survived and responded later [5]. For follow-up outcomes, prespecify the reporting grace period and event window separately. Compare respondents with those lost before ascertainment.

**Recurrent events.** Repeated reports of one event count once. Require evidence of distinct episodes using event identifiers, intervening recovery or clinically justified separation. A reported count since the previous visit belongs to that interval. Analyze counts over nonoverlapping intervals with observed time as an offset and account for within-person clustering. Never invent event dates or sum overlapping recall windows.

**Time-to-event analysis.** Use interval-censored methods when valid bounds bracket onset and the observation process supports that inference [6]. A transition in reported current status alone brackets a change in reporting. When follow-up begins after the chosen time origin, account for left truncation using delayed entry for those still at risk and assess dependence between entry and outcome [7]. A person already affected at entry is prevalent for that endpoint. No statistical adjustment restores an unobserved disease-free period.

## References

1. OHDSI. [OMOP CDM v5.4](https://ohdsi.github.io/CommonDataModel/cdm54.html). Observation period, condition occurrence and observation.
2. OHDSI. [OMOP CDM v5.5](https://ohdsi.github.io/CommonDataModel/cdm55.html). Observation period, condition occurrence and observation.
3. OHDSI. [General conventions](https://ohdsi.github.io/CommonDataModel/dataModelConventions.html). Time span of available data.
4. Nanditha NGA, Dong X, McLinden T, et al. The impact of lookback windows on the prevalence and incidence of chronic diseases among people living with HIV. BMC Med Res Methodol. 2022;22:1. [doi 10.1186/s12874-021-01448-x](https://doi.org/10.1186/s12874-021-01448-x).
5. Hernán MA, Sterne JAC, Higgins JPT, et al. A structural description of biases that generate immortal time. Epidemiology. 2025;36:107–14. [doi 10.1097/EDE.0000000000001808](https://doi.org/10.1097/EDE.0000000000001808).
6. Turnbull BW. The empirical distribution function with arbitrarily grouped, censored and truncated data. J R Stat Soc Series B. 1976;38:290–5. [doi 10.1111/j.2517-6161.1976.tb01597.x](https://doi.org/10.1111/j.2517-6161.1976.tb01597.x).
7. Vakulenko-Lagun B, Qian J, Chiou SH, et al. Nonparametric estimation of the survival distribution under covariate-induced dependent truncation. Biometrics. 2022;78:1390–401. [doi 10.1111/biom.13545](https://doi.org/10.1111/biom.13545).
