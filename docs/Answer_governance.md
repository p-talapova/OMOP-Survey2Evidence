# Reusing categorical answers across questionnaires

**Proposed decision for the Vocabulary and Survey working groups**

Reuse an existing Standard answer when its meaning and response scale match. Keep the question, respondent, time frame and polarity in the interpretation rule. Create a source concept only when a separately governed code requires representation. This is a proposal for curation and study design. OHDSI describes multiple survey representations and has no universal survey coding rule [1].

## Decide what needs its own identifier

| Situation | Recommended action |
|---|---|
| A new form offers a generic Yes, with no independently maintained answer code | Bind the option directly to an approved Standard value in the form dictionary. Store the literal in the event's source value. The new form requires **zero** new Yes concepts. |
| A site encodes the response as `Y`, `1` or a translated label | Maintain a local crosswalk keyed by system, form version, item, answer list and raw code. Verify that `1` really means Yes for that item. Keep these aliases outside the distributed vocabulary. |
| An upstream terminology publishes a stable, supported answer code | Reuse its existing source concept across all eligible questions. Retain distinct published codes when required for provenance, maintenance or round-trip conversion. Several source concepts may legitimately map to one Standard answer [1,2]. |
| A response encodes additional meaning, such as “Yes, previously” or “Yes, on most days” | Preserve the time or frequency distinction. Select an exact existing answer where possible. Review gaps before requesting a new concept. A generic Yes loses information. |

Before adding a source concept, record its issuing authority, code scope, release, formal definition and evidence that the code is maintained independently. Check whether its identity already exists. A generated question-specific key, a display label or a different screen position alone is insufficient. If a locally needed concept cannot be represented otherwise, follow the OHDSI custom concept rules in a separate local vocabulary [3].

**Keep three relationships separate.** A form dictionary specifies permitted options. An event records the option selected. A rule interprets the pair. “Yes” to a negatively phrased question can imply absence of the target state. Never map a shared Yes directly to a disease or device. A direct question-to-Standard-answer binding is feasible in a study dictionary. Adding such edges to a distributed vocabulary requires review against that vocabulary's build and QA conventions.

## Worked example from T1DX

The working manual tables reviewed on 18 December 2026 contain 70 questions, 187 answers and 234 `Has Answer` relationships across 20 questions. Each of these three generic answers has **one** source concept and one `Maps to` target [4,5].

| Meaning | T1DX answer | Standard LOINC target | Distinct linked questions |
|---|---|---|---:|
| Yes | `T1DX0185` | `LA33-6` | 5 |
| No | `T1DX0110` | `LA32-8` | 5 |
| Unknown | `T1DX0179` | `LA4489-6` | 18 |

These 28 question–answer links reuse three source answer concepts. The current T1DX snapshot contains no redundant copies of these three answers. Across future instruments, a shared dictionary can avoid generating even one extra Yes per instrument when no upstream code exists. Preserve the existing T1DX codes. Its current design expects native answer endpoints for `Has Answer` [5]. Verify each site's installed release before using concept IDs.

For example, `cgm_binary = No` and `connected_pen_binary = Yes` at one assessment indicate different device-use states. The selected answer belongs to its own question, even when the questions share an allowed value set. Unknown has a separate status. Declined, skipped by design, absent record and unresolved mapping also require separate audit states. None qualifies as an explicit No.

## Preserve the source during ETL

In both CDM v5.4 and v5.5 use `value_as_concept_id` for the mapped categorical answer and `value_source_value` for the original result in OBSERVATION or MEASUREMENT. The question's source field describes the item. In v5.5, `value_as_source_concept_id` can retain an OMOP-supported source answer concept. In v5.4, maintain additional source coding in local provenance keyed by event table and primary key [2,6]. Do not create a source concept solely to populate an optional field.

Use `0` for a present categorical result without a mapping and `NULL` where no categorical result exists [2]. An explicit mapped Unknown keeps its actual concept ID. Preserve source distinctions locally when the Standard answer is broader. A missing event alone gives no information about whether the question was shown.

## Review and migration

1. **Profile a frozen release.** Count distinct active incoming source codes per Standard answer, distinct questions per source answer, duplicate active edges and ambiguous mappings. Separate source-issued identities from generated aliases. Report the fraction of eligible option bindings that reuse an existing target and the number of new generic concepts introduced without an independent source code. The proposed target for the latter count is zero.
2. **Review candidates.** Compare scope, definitions, polarity, scale, language and version. Many incoming mappings or identical labels trigger review only. Calculate the number of avoidable aliases after curator adjudication. Keep a decision log with reviewers and effective dates.
3. **Migrate prospectively.** Freeze a versioned old-to-new crosswalk. Preserve released identifiers and historical source codes. Change local lookup rules for future loads. Refer distributed vocabulary corrections to the steward. Use a replacement relationship only for a verified safe successor under the relevant release process [5]. Never delete, recycle or silently renumber released IDs.
4. **Run both mappings on the same records.** Compare allowed options, answer states, person-level membership, index dates, numerators and denominators by site and instrument version. Require no unexplained changes. Test the opposite CGM and pen answers, an explicitly unknown response, a skipped question and an unmapped code. Retain the previous dictionary for rollback.

## References

1. OHDSI. [The Book of OHDSI. 2nd ed. Chapter 5, including section 5.4.6 on survey coding](https://ohdsi.github.io/BookOfOhdsi-2ndEdition/representation/vocabularies.html).
2. OHDSI. [OMOP CDM v5.5. OBSERVATION, MEASUREMENT and CONCEPT](https://ohdsi.github.io/CommonDataModel/cdm55.html).
3. OHDSI. [Custom concepts](https://ohdsi.github.io/CommonDataModel/customConcepts.html).
4. OHDSI. T1DX Manual Layer. Concepts and relationships. Counts apply to the working spreadsheet last modified 13 October 2026.
5. OHDSI. [Build instructions at commit b85b61c](https://github.com/OHDSI/Vocabulary-v5.0/blob/b85b61c66dd1582dc304ecd975e7d82a1b218e88/T1DX/manual_work/README.md).
6. OHDSI. [OMOP CDM v5.4. OBSERVATION and MEASUREMENT](https://ohdsi.github.io/CommonDataModel/cdm54.html).
