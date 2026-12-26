# Binary response analysis in Python

Use this module for one binary outcome per eligible, independent person with a prespecified categorical stratum known before response. It uses only the Python standard library. The assumptions and definitions in [Response.md](Response.md) apply.

```python
from survey2evidence.response import survey_response, run_example

# Six eligible people, each with one opportunity. No confidence intervals requested.
fit = survey_response(
    y=[1, 0, None, 1, 0, None],
    x=["A", "A", "A", "B", "B", "B"],
    id=range(6), B=0,
)
print(fit["bounds"], fit["flags"])
print(fit["estimates"])
run_example("results/python_demo")
```

Supply **1** for a verified positive, **0** for a verified negative and **None** for a missing applicable result. Resolve linkage problems and conflicting responses first. Retain the original reason for each missing value. Structural ineligibility requires a different target definition. Supplying person IDs enables a uniqueness check. No person-level data are exported by the estimation function.

The returned dictionary contains estimates, strata, diagnostics, bounds and flags. Set `delta` to finite natural-log odds ratios for missing versus observed results in each stratum. The program always includes zero, corresponding to missing at random conditional on the supplied strata. The default shifts correspond to odds ratios 0.5, 1 and 2. The standardized estimate is unavailable if a stratum has no observed outcomes. If a stratum has missing outcomes and observed risk 0 or 1, nonzero shifts are undefined. The bounds assume a well-defined binary outcome for everyone and correct observed classifications.

The default percentile bootstrap uses 2,000 independent-person resamples and a local seed of 2026. Intervals require at least 1,000 draws, adequate cell counts and an estimate defined in every replicate. Inspect `ciStatus` and `validReplicates` for each row. The default `min_cell=10` is an example diagnostic threshold. It does not enforce any disclosure-control policy. Bootstrap cost scales with the number of people times the number of draws. Set `B=0` during large feasibility checks.

## Reproducibility

Run `python -m unittest discover -s tests -p test_response.py` from the study root. Tests compare the five point estimates with the original R reference in results/demo/response_example.csv and separately exercise missingness, support and input checks. The Python generator and R generator produce different resamples. The regression test allows a two-percentage-point Monte Carlo tolerance for interval endpoints in this fixed example.

The example comprises 400 synthetic people and is separate from the OMOP cohort fixture. Of 200 known responses, 70 are positive. The observed proportion is 35%, the standardized estimate is 50% under conditional missing at random, and the identification bounds are 17.5–67.5%. In the Python example the percentile intervals are 28.15–41.71% and 42.61–56.98%, respectively.

For repeated assessments, informative observation times, dependent sites or complex samples with survey weights, adapt the design and variance estimator before analysis.
