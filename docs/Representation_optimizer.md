# Which survey assertions need a reusable code?

A "Yes" on a connected-pen item answers a different question from a "Yes" on a continuous glucose monitoring (CGM) item. The study asks when it is useful to give the combined meaning a stable, queryable code. The research question, the site population and the original responses are held fixed.

## Run the experiment

Use Python 3.10+ with its standard SQLite library (3.25+ for window functions). From the extracted source folder run

```sh
python -m survey2evidence optimize
python -m survey2evidence optimize --seed 77 --people-per-cell 120 --budget 6 --output results/alternative
```

Open the [live experiment](https://p-talapova.github.io/OMOP-Survey2Evidence/optimizer.html) or open `results/optimizer/Survey2Evidence_Optimizer.html` locally after the first command. All calculations use synthetic data. The optimizer is a separate SQLite experiment within the existing package. It neither connects to a clinical database nor requires PostgreSQL or HADES. The earlier PostgreSQL study and its own fixtures remain available using the check command.

## Model and units

- A fixed synthetic protocol covers six binary self-reports. Current CGM, connected-pen and insulin-pump use, personal history of asthma, family history of asthma and current smoking have different semantics. A self-report about a relative remains a family-history report.
- The default experiment has 80 distinct people per site and version, two sites and three versions. V1 and V2 contribute 320 people. V3 holds out 160 different people and a changed coding scheme. Neither site is held out. Each person has three administrations within one version. The last administration becomes available at index and is excluded by the strict pre-index rule.
- Ground truth is generated before raw encoding. It includes explicit yes, explicit no, unknown, refusal, skipped, missing and conflicting responses. This is truth about survey responses, not clinically adjudicated disease. The source generator and reviewed lookup CSV are separate.
- A study-specific source adapter mirrors an administration, an item opportunity and linked response events. Versioned dictionary keys include site, form, question and raw answer. The template is deliberately smaller than a full [OMOP CDM](https://ohdsi.github.io/CommonDataModel/cdm54.html). Its local strings are never inserted into the official vocabulary.
- The most recent eligible assessment controls each item. Duplicate identical events collapse with all source IDs retained. A same-day disagreement is unresolved. If any value lacks a mapping, the more conservative unmapped status takes precedence. A skipped or missing opportunity prevents fallback to a previous affirmative response.
- A conjunction is negative if any requirement is contradicted, positive if all requirements hold and unresolved otherwise. A negative literal requires an explicit No. A derived record cannot independently confirm its own source.

## Representation choices

A binary variable for each item chooses whether to expose its signed results through stable study codes. The 64 possible subsets include pairs only, 62 hybrid policies and full representation. All preserve the original records. Selection applies to both polarities together.

There are two pre-existing, fictional study tokens for affirmative CGM and pen reports. Ten more would be needed to represent all six items. This catalog is an experimental assumption, not an assessment of actual OMOP vocabulary coverage. The full policy models one implementation of precoordinated answers. A stable concept, a stored assertion and a new vocabulary entry are distinct decisions.

For each policy, the pair-aware interface reads the item interpretation computed in SQL. The restricted interface accepts separate positive and negative code sets. When an item is supported, absence of either sign means unresolved. When an item is unsupported, the entire query abstains. Such a query receives no credit and never classifies a person as negative. This deliberately limited consumer is a model, not a claim about ATLAS, HADES or another specific tool.

Each task is one of 12 queries at one site using one interface. The mixed workload has 48 tasks. A task earns one point only if the positive, negative and unresolved person sets all match a separately implemented reference partition. The development check pools disjoint IDs across V1 and V2 per site, so every person's status must agree in both versions. For each phase, a per-item cache enables exact projection onto each subset. The tests compare direct materialization against that projection for all 64 policies.

## Four objectives

1. Maximize equally weighted exact tasks on the development workload.
2. Minimize additional local tokens.
3. Minimize the incremental number of signed emitter bindings requiring a change from V1 to V2. One binding for each polarity changes when a selected item's source question changes. Shared dictionary work is constant across policies and excluded. This proxy assumes direct item bindings, and would differ for a different ETL architecture.
4. Minimize the number of additional deduplicated signed records in development. This is a storage proxy. It cannot be interpreted as runtime or labor cost.

Traceability, context and faithful handling of uncertainty are mandatory. Development mismatches stop selection. A policy is Pareto efficient if no other policy is at least as good in every objective and strictly better in one. The selected policy maximizes coverage within the chosen code limit and then minimizes the remaining three quantities in order. The lowest policy ID breaks exact ties. The plot shows a two-dimensional projection of the full frontier. Some points overlap.

## Results and falsification

| Default mixed workload | Additional codes | Changed bindings | Derived rows | Exact V3 tasks | V3 with mapping gap |
|---|---:|---:|---:|---:|---:|
| Pairs only | 0 | 0 | 0 | 24/48 | 20/48 |
| Hybrid, policy 7 | 4 | 6 | 703 | 38/48 | 30/48 |
| Full, policy 63 | 10 | 8 | 1,379 | 48/48 | 40/48 |

With only the pair-aware interface, pairs alone reproduce all 24 tasks under complete mappings. With mixed usage and four new tokens the selected policy supports three device items. All 24 pair-aware tasks and 14 of the 24 code-only tasks are exact. The other ten lack the required codes. With ten tokens, full representation maximizes mixed coverage. These results are conditional on the supplied task list, the consumer restrictions and the existing token inventory. The synthetic experiment does not prove that a hybrid always wins.

The V3 dictionary is supplied before evaluation, not learned from V3. The stress test removes the positive CGM mapping at site B without refitting. Eighteen affirmative reports become unresolved and four conflicting reports become unmapped. Detailed agreement drops from 960/960 to 938/960. The four conflicts remain unresolved in the three-way cohort analysis. Four CGM-dependent queries change at that site in each supported interface. The agreement of 38 out of 48 tasks measures query support plus exact reproduction. It is not a diagnostic accuracy of 79 percent.

## Outputs and audit

| Artifact | Contents |
|---|---|
| benchmark.json | Aggregate model used by the HTML report |
| policies.csv | Four objectives, frontiers and validation scores under each workload |
| query_audit.csv | Query, site, phase, three-way counts, disagreement and code support for the selected mixed policy |
| bindings.csv | Reusable versus new local tokens for each polarity |
| synthetic_lineage.csv | Synthetic item states, original administration and observation IDs, and chosen tokens |
| ../trialfrontier.csv | Separate replay using the optional TrialFrontier example |

The HTML contains only aggregates. Sliders change the on-screen policy. CSV exports use the initial mixed policy and command-line limit. Synthetic lineage is for local inspection only. Do not repurpose this export for real participants.

## TrialFrontier replay

An optional adapter requires the separate, trusted TrialFrontier 0.1 source folder. Pass its location explicitly. The script imports its Python modules and generates only synthetic data.

```sh
python examples/trialfrontier.py ../omop-trial-feasibility
```

The adapter reuses the trial's base roster, feeds its original response events through the survey resolver and verifies person-level agreement against the trial's independent prescreening SQL. It then applies policies 0, 7 and 63 to the same CGM question. All three produce the same candidate IDs under each fixed mapping scenario. With the V1 dictionary alone, sites B, C and H allow 305 reviews. With V1 and V2, sites D, E and G allow 343. The change is attributable to mapping coverage in this constructed trial, not a benefit of adding codes. Actual spend is €109,000 versus €110,000 under a shared ceiling of €110,000. These are ceilings on prescreening, not estimates of enrollment.

## Next validation

A real study would pre-register the expected query workload, test another site's untouched instruments, confirm the meanings and time frames with domain specialists, measure ETL and maintenance costs, and compare patient classifications against an independently adjudicated reference. No clinical deployment or OHDSI endorsement is implied.
