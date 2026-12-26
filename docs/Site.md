# Site data contract and interpretation

## Before the first run

Paths below are relative to survey2evidence/study in the source distribution.

Create one target row per person per profile. Select eligibility independently of the response. If only completed forms are available, restrict the claim to respondents. Do not fabricate invitations. Define the meaning of a visit, a scheduled wave, a completed administration and a recorded score in writing. Distinguish the person described, the respondent and the author of the record.

The study operates downstream of the [OMOP CDM](https://ohdsi.github.io/CommonDataModel/cdm55.html). The input tables in sql/contract.sql are a local interface. The [Survey Sub-WG proposal](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789) is a modeling proposal. This interface can consume multiple physical layouts.

| Table | Required meaning |
|---|---|
| target | One person, profile and prespecified eligibility date. Select the first eligible opportunity or another prespecified one. A new target is required for another time origin. |
| administration | Unique source-backed ID across profiles, subject, canonical form version, respondent, status, assessment date and date known. The assessment date is the index visit for a T1DX status. In the items profile a nonadministered form uses the planned opportunity date. Retain original timestamps and invitation history locally. |
| link | One validated owner per typed OMOP event. Use the table and its primary key together. Store one row per selected option, the repeated slot ordinal and, where available, native source answer code. A question with many options can have several event rows. Distinct form events may share a date. |
| associated_event | An optional directed link from a source item to a related event, with semantic origin at the question, answer or assertion. Include all known downstream copies before using independent evidence. This is an evidence map, not a universal OMOP relationship. |
| approved_condition_type | Allowlist for independent diagnosis sources. An empty list blocks the clinical branch. When a type mixes chart and survey records, do not approve it globally. Require a reviewed record-level source partition first. |
| item_opportunity | A routing log by administration, item and repeat. Set disposition from the actual delivery and response metadata. Use answered only for applicable, interpretable coded or numeric responses. Use unknown for explicit uncertainty. An absent log is unmeasured coverage. |

The raw items path accepts all respondents and versions and reports them separately in sq_items. Use one prespecified form family per run for coverage comparisons. A missing answer and a question hidden by branching differ. sq_completion describes index-day slots. Row counts across categories can exceed the number of persons. A multiselect has one slot and multiple responses. Do not add category-specific people to derive a person denominator. This prototype does not parse free text, score unreported instruments, or impute item routing.

## Source adapters

- For a parent OBSERVATION and FACT_RELATIONSHIP, select one reviewed direction, restrict the source and destination domains, resolve the child primary key, verify the same person, retain the parent's form/version metadata and reject ambiguous links. Reciprocal relationships are not extra responses.
- For a site-specific SURVEY_CONDUCT extension, use its documented key and foreign-key convention. Do not require a v6 table on v5.x sites. For v5.5, the optional value_as_source_concept_id can identify a source answer. For v5.4 a local table can retain the native code. Resolve standard value_as_concept_id against the installed vocabulary.
- For an event alone, require independent evidence of its provenance. A total with no known respondent or administration can support a separate recorded-score feasibility analysis. The primary paired analysis expects verified self-report metadata. Never invent a shared form based on person and date.
- Multiple concurrent forms must not share item rows. The current link table permits one owning form per typed event. For nested forms use the lowest uniquely identified instance with a local hierarchy table. For multiple study profiles using the same event, run separate input snapshots or build a reviewed many-to-many extension.

## Profile decisions

For the asthma example, LOCAL codes are illustrative placeholders, not OMOP concepts to load. Replace the rows in sql/02_rules.sql with approved site or shared vocabulary tuples. Use identical clinical scope, experiencer, polarity and reference period. Review each form version before assigning ASTHMA-v1. The true clinical comparison is optional. In the prototype it uses exact SNOMED 195967001, approved source types, and a contiguous 365-day lookback. Review status and descendants before clinical use. Retain inadequately observed people in attrition. Historical diagnoses and family history do not qualify as current reports.

For T1DX, the [branch snapshot](https://github.com/OHDSI/Vocabulary-v5.0/tree/b85b61c66dd1582dc304ecd975e7d82a1b218e88/T1DX) builds a vocabulary. It does not contain a patient cohort or determine local form-instance IDs. The inventory in config/t1dx_inventory.csv is a question-level derivation from the working manual layer, reviewed on 18 December 2026. Preserve all codes as text. The 70 questions are indexed for review. An answer_count of zero means no enumerated Has Answer path in this snapshot. It does not invalidate numeric or date fields. The implemented profile binds cgm_binary and cgm_use_perc. It requires both question concepts and three active answer paths. The native source code, when supplied in link, must agree with the Standard answer. A site that uses another source namespace needs its own crosswalk. A percentage requires a valid UCUM percent unit and a matching administration.

For PHQ-9, verify [44261-6](https://loinc.org/44261-6) against the installed Standard concept. Do not substitute the [panel](https://loinc.org/44249-1). In the August 2026 local vocabulary extract the total was concept 3042932 in Observation. The July WG proposal favors MEASUREMENT for validated totals. The demo exercises both layouts. Site mode rejects off-domain rows by default. An explicitly reviewed exception in config/protocol.csv still produces an audit count. A total should have valid units and operator semantics under the site's rules before input. Keep only original, finalized totals and remove retracted copies upstream. Verify that 0 is a genuine score. No item sum is reconstructed.

## Output and release checks

- sq_target and sq_admin expose eligibility and attrition. sq_evidence, sq_assertion, sq_trace and sq_reported_fact preserve the route to the evidence. sq_reported_fact identifies supported, positive assertions in the study schema. Its evidence_date cannot be reused as event onset. Clinical table writes are outside the study.
- sq_binary classifies one person per categorical profile. Missing, off-index, unknown and conflicting inputs never become negative. sq_cgm requires an unambiguous positive administration. The mean percentage describes only users with valid percentages.
- sq_scores checks the reported total at administration level. sq_day excludes discordant same-day totals and late pre-index entries. sq_pair uses the last observed baseline in days −30 to −1 and nearest day 90 in days 60 to 120, breaking ties toward the earlier date. Partial-window participants remain in the main denominator. Review full_window separately. Outcome cutoffs and linkage lag must be frozen before building the input.
- sq_metrics reports n with a supporting denominator. For a mean, n is the number contributing and denominator the eligible pool. A missing estimate means undefined, not zero. The lower and upper proportions are bounds for a binary state assumed defined in every target member. If some people are structurally ineligible, redefine the target first.
- The study exports aggregate tables only. The agreement table cross-classifies sources, not diagnostic truth. Reconcile all cohort counts, version changes, measurement frequency, nonresponse by arm and site, linkage failures and vocabulary drift before releasing results. Never pool data sources with incompatible estimands.

## Reproducibility

Keep a private manifest containing the site, CDM and vocabulary releases, data cutoff, target cohort and concept set versions, all transformations, known capture gaps, invitation policy, suppression rule, code hashes, session information, diagnostics and sign-off. The Python manifest.json records selected execution parameters and a digest of the rendered study SQL. It is not a substitute for the site manifest.
