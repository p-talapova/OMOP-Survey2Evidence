# Inventory and verification · 0.3.0a2

This alpha was reviewed against the 0.3.0a1 source distribution. The study protocol keeps its original identifier, 0.2.0a1. The package version identifies the software used to run it. All checks here use synthetic data.

## What is in the repository?

| Component | Purpose | Evidence or entry point |
|---|---|---|
| Python package and CLI | Run studies, context rules and response analysis | [Commands](survey2evidence/__main__.py), [runner](survey2evidence/runner.py), [notebook](Survey2Evidence.ipynb) |
| PostgreSQL study | Link records and build 18 cohort definitions across four profiles | [Definitions](survey2evidence/study/config/cohorts.csv), [SQL](survey2evidence/study/sql), [fixtures](survey2evidence/study/tests) |
| Representation optimizer | Compare 64 ways to encode six binary reports for 12 queries | [Python](survey2evidence/representation_optimizer.py), [SQLite rules and report](survey2evidence/study/optimizer) |
| R implementation | Check the shared SQL and independent response estimators | [R runner](survey2evidence/study/run.R), [frozen tables](results/demo), [synthetic cohort rows](results/r_synthetic_cohort.csv) |
| Study methods | Distinguish executable examples from research protocols | [Guide](https://p-talapova.github.io/OMOP-Survey2Evidence/guide.html), [scenarios](docs/Scenarios.md), [HADES adapter](docs/HADES.md) |
| Interactive pages | Compare evidence rules and test changes to mappings | [Site builder](web/build.py), [GitHub Actions](.github/workflows/pages.yml) |

The study, response analysis and optimizer use separate populations. The T1DX inventory lists 70 questions. The executable device example uses two. The [optional TrialFrontier replay](examples/trialfrontier.py) has a [saved synthetic result](results/trialfrontier.csv) from the earlier benchmark. It requires a separate project and is outside this verification run.

## What the review changed

| Finding | Change and regression coverage |
|---|---|
| A missing respondent or unrecognized disposition could authorize a signed self-report in the optimizer. | Resolve these records as unmapped. Test them alongside conflicting and skipped responses. |
| A missing person or site overlap could distort the benchmark denominator. | Check person and item coverage against the reference before awarding credit. Preserve one-pass item selections. |
| The mapping-gap test reprocessed earlier form versions. | Resolve only V3 on replay. All 64 strategies retain their original default results. |
| Site views can contain columns beyond the input contract. | Select contract fields explicitly and test with an additional private column. Reserve a new output directory before creating the study schema. |
| A total or percentage could contain both a numeric and a coded answer. | Flag ambiguous numeric records. Keep the independent device-use question separate from percentage validity. Require a Standard T1DX question for the answer path check. |
| The original R comparison refreshed cohort rows while reusing saved aggregate tables. | Regenerate all comparison files in a separate directory and check the response sensitivity parameters as well as point estimates. |

## Technical checks

The local run used Python 3.10.11, PostgreSQL 19.0, R 4.6.1 and Node.js 24. The [workflow](https://github.com/p-talapova/OMOP-Survey2Evidence/actions/workflows/pages.yml) also checks Linux against the frozen R reference before deploying.

| Check | Observed result |
|---|---|
| Python, including the optional PostgreSQL regression | 63 tests passed |
| Synthetic PostgreSQL study | 50 SQL assertions and 11 site checks passed |
| Python compared with both frozen and regenerated R results | 109 cohort rows and 11 tables matched, including duplicates. All five response point estimates agreed within floating-point tolerance. |
| Bootstrap intervals | Maximum endpoint difference of 0.75 percentage points. Python and R use different random generators. |
| Cohort explorer | All 48 combinations of 12 participants and four rules passed |
| Coding experiment | All 66 combinations of workload, code limit and mapping scenario passed. Each combination checks the displayed outcome and inspects all 64 policies. |
| Packaging | Built and installed the wheel offline, then ran the optimizer and response example outside the checkout. |

## Reproduce the checks

From the repository root, use a non-root account with the PostgreSQL binaries available. Set `SQ_TEST_POSTGRES=1` in the environment to include the database edge-case test. Otherwise unittest reports one skip.

```sh
python -m unittest discover -s tests
python -m survey2evidence check
python tests/compare.py
python -m survey2evidence optimize
python web/build.py
node tests/explorer.cjs
node tests/report.cjs _site/optimizer.html
```

For an independent run of the R driver, keep the supplied study settings and run the following after the Python check. This writes to `results/r_check/` and leaves the frozen reference unchanged.

```sh
Rscript --vanilla tests/compare_reference.R
python tests/compare.py --fresh-r
```

To install offline, run the following from a source checkout in a clean Python environment.

```sh
python build_wheel.py
python -m pip install --no-deps --no-index dist/survey2evidence-0.3.0a2-py3-none-any.whl
python -I -m survey2evidence doctor
```

## What remains unverified

The runners share SQL, so matching tables cannot exclude a shared interpretation error. The browser examples measure technical reproducibility. Neither the patient classifications nor the saved scores have undergone independent clinical adjudication. A live CDM, network study, alternate database engine, complete HADES installation and causal analysis require separate evaluation.

Only three HTML files enter the Pages artifact. The explorer checks its synthetic membership against a fixed example before rendering. The optimizer embeds aggregate results. Site exports, row-level audit files and database connection settings are excluded.
