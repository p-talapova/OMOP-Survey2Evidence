# Survey2Evidence

**Build OMOP cohorts from questionnaire responses and trace why each person qualifies.** Survey2Evidence is a Python and PostgreSQL toolkit for teams who use surveys, registries and patient-reported outcomes in observational research.

[**Open the cohort explorer →**](https://p-talapova.github.io/OMOP-Survey2Evidence/) · [How to use Survey2Evidence](https://p-talapova.github.io/OMOP-Survey2Evidence/guide.html#start) · [Compare coding strategies](https://p-talapova.github.io/OMOP-Survey2Evidence/optimizer.html) · [Study guide](https://p-talapova.github.io/OMOP-Survey2Evidence/guide.html)

## Three people report asthma. Three have a clinical record. How many are the same people?

**One.** In this 12-person synthetic study, the two sources give identical counts and identify different groups. One participant says “No” today but has a diagnosis recorded seven days earlier. Another says “Yes” and has a condition record copied from that answer. Counting that copy as independent evidence would let a questionnaire confirm itself.

| Evidence required | People who qualify | Cohort ID |
|---|---:|---:|
| Current self-report with 365 days of observation | 3 | 107 |
| Independent asthma record in the preceding 365 days | 3 | 103 |
| Both sources | 1 | 104 |
| Either source, counting each person once | 5 | 105 |

## How to use Survey2Evidence

Start in your browser with the [synthetic study](survey2evidence/study/tests/fixture.sql). No installation, login or upload is required.

1. **Choose a rule.** Open the [cohort explorer](https://p-talapova.github.io/OMOP-Survey2Evidence/) and select **Both sources**. Only the overlap qualifies, so the count is **1 of 12**.
2. **Check one decision.** Under **Follow one response**, choose **02 · A copied record**. The participant answered “Yes”. A condition row copied from that answer cannot corroborate it.
3. **Change the rule.** Select **Either source**. The count rises to **5 of 12**, and participant 02 is now included. The source records stayed the same.
4. **Test a mapping.** Open the [coding experiment](https://p-talapova.github.io/OMOP-Survey2Evidence/optimizer.html), select **Reset**, then **Mapping gap**. Exact matches fall from **38 to 30 of 48 tasks**. Find **Current CGM use** in the site comparison to see which site changed.

The [step-by-step guide](https://p-talapova.github.io/OMOP-Survey2Evidence/guide.html#start) explains how to interpret the results, [run the examples locally](#run-locally) and [prepare a site study](docs/Site.md).

## What problem does this solve?

“Which conditions do you have?” → “Asthma” and “Do you have asthma?” → “Yes” can express the same report. “Has your daughter had asthma?” → “Yes” describes someone else. A search for either *asthma* or *yes* alone misses that distinction.

Survey2Evidence keeps the question and answer together with the form version, respondent, date and source event. Reviewed rules turn those records into study-specific evidence. The study can then distinguish a current report, a past event, a relative’s history, an explicit negative and an unresolved response.

| If you work on… | You can use Survey2Evidence to… | Start here |
|---|---|---|
| Phenotypes and epidemiology | Compare cohort membership under different evidence rules and check the denominator when responses are missing. | [Cohort explorer](https://p-talapova.github.io/OMOP-Survey2Evidence/) |
| OMOP ETL and data quality | Trace a result to its source, check version and timing, and detect duplicate evidence or conflicting answers. | [Site data contract](docs/Site.md) |
| Vocabularies and terminology | Test when a question–answer pair is sufficient and when a combined meaning needs a dedicated code. | [Coding experiment](https://p-talapova.github.io/OMOP-Survey2Evidence/optimizer.html) |
| Registries and outcomes research | Check that a device-use percentage belongs to the right visit, or pair valid PHQ-9 totals over time. | [Worked notebook](Survey2Evidence.ipynb) |

These decisions recur in OHDSI discussions about [survey meaning](https://forums.ohdsi.org/t/survey-vocabularies-in-omop/12462/8), [selecting people by answer](https://forums.ohdsi.org/t/survey-data/7050), [changing forms](https://forums.ohdsi.org/t/how-to-link-content-observations-with-different-versions-of-survey/6970) and [survey harmonization](https://forums.ohdsi.org/t/vocabulary-wg-meeting-august-25-surveys/25789).

## How many new codes are worth maintaining?

The [interactive experiment](https://p-talapova.github.io/OMOP-Survey2Evidence/optimizer.html) compares **64 strategies** on 480 synthetic people across two sites and three questionnaire versions. Every strategy retains the original responses. Only the additional codes change.

Try the default **Mixed** setting with four new local codes. Of 48 query tasks, 38 reproduce the reference groups exactly and 10 require codes the strategy does not provide. Now choose **Mapping gap**. Removing one site's mapping for a positive continuous glucose monitoring (CGM) response drops exact matches to 30. Eight tasks now return different membership.

If the tool can read the question and answer together, try **Pair-aware SQL** with a limit of zero. All 24 tasks match with complete mappings. This is a reason to test the queries a team actually runs before adding concepts.

A task is one query at one site through one interface. Exact agreement requires the same positive, negative and unresolved people. The experiment measures query support and reproducibility on synthetic responses. [Methods and assumptions](docs/Representation_optimizer.md) explain the simulated interfaces, local codes and costs.

## Run locally

Use Python 3.10+ with SQLite 3.25+ from a source checkout. The Python runtime uses the standard library. These two examples require no PostgreSQL server.

```sh
git clone https://github.com/p-talapova/OMOP-Survey2Evidence.git
cd OMOP-Survey2Evidence
python -m survey2evidence optimize
python -m survey2evidence response
```

Open `results/optimizer/Survey2Evidence_Optimizer.html` in a browser. The adjacent CSV files contain the policies, query results, code assignments and synthetic response traces. The separate [nonresponse example](docs/Python_response.md) writes estimates for 400 synthetic people to `results/python_response/`.

### Reproduce the cohort study

Install PostgreSQL server tools locally and run as an unprivileged user. Set `SQ_PG_BIN` to the PostgreSQL bin directory if discovery fails. The check starts a disposable, password-protected cluster on loopback and ignores existing PostgreSQL connection settings.

```sh
python -m survey2evidence doctor
python -m survey2evidence check
python tests/compare.py
```

Inspect `results/python_demo/counts.csv`, `agreement.csv`, `event_flow.csv` and the synthetic cohort rows. The [18 cohort definitions](survey2evidence/study/config/cohorts.csv) cover questionnaire completion, current asthma, CGM use and PHQ-9 scores. See the [validation record](VALIDATION.md) for test commands and the R comparison.

### Use the package at a site

Read the [input contract](docs/Site.md) before running `python -m survey2evidence site`. A site supplies its own reviewed mapping, event links, eligibility data and database configuration. The runner reads source tables, creates a new study schema and exports local aggregates and a manifest. Review small cells before sharing any results. Keep private data outside the public repository.

The [optional R adapter](docs/HADES.md) passes prepared cohorts to HADES. The [study pipeline](docs/Pipeline.md) and [scenario catalogue](docs/Scenarios.md) distinguish implemented analyses from proposed study designs.

## Status and contributions

**0.3.0a2 · Independent research prototype · [Apache 2.0](LICENSE)**

The PostgreSQL study uses project-specific input tables alongside the [OMOP CDM](https://ohdsi.github.io/CommonDataModel/cdm54.html). This project is independent of OHDSI. Clinical validity, real-site performance, other SQL dialects and end-to-end HADES execution remain unverified.

[Open an issue](https://github.com/p-talapova/OMOP-Survey2Evidence/issues) with a synthetic question, answer, respondent, time frame and expected cohort decision. A useful test case is one where two plausible interpretations select different people. Please omit patient data and private site details.
