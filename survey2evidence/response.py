"""Binary response estimates for independent people in a known target population."""

from __future__ import annotations

import csv
import math
import random
from bisect import bisect_right
from collections import Counter
from itertools import accumulate
from numbers import Real
from pathlib import Path


def _labels(values, n, field):
    if isinstance(values, (str, bytes)):
        raise ValueError(f"Supply one {field} per person.")
    values = list(values)
    if len(values) != n or any(
        not (isinstance(v, str) and v.strip() or isinstance(v, Real) and math.isfinite(v))
        for v in values
    ):
        raise ValueError(f"Missing or invalid {field}.")
    return values


def _logistic(z):
    # Avoid overflow even with very large finite sensitivity parameters.
    e = math.exp(-abs(z))
    return 1 / (1 + e) if z >= 0 else e / (1 + e)


def _estimate(counts, shifts):
    yes, no, missing = counts[::3], counts[1::3], counts[2::3]
    count = [a + b for a, b in zip(yes, no)]
    pos, known, total = sum(yes), sum(count), sum(counts)
    crude = [known / total, pos / known if known else None]
    if not all(count):
        return crude + [None] * len(shifts)
    adjusted = (pos + sum(m * a / r for m, a, r in zip(missing, yes, count))) / total
    impute = [(m, a, b) for m, a, b in zip(missing, yes, no) if m]
    boundary = any(not a or not b for m, a, b in impute)
    for shift in shifts:
        if shift == 0:
            crude.append(adjusted)
        elif boundary:
            crude.append(None)
        else:
            extra = sum(m * _logistic(math.log(a / b) + shift) for m, a, b in impute)
            crude.append((pos + extra) / total)
    return crude


def _quantile(sorted_values, probability):
    q = (len(sorted_values) - 1) * probability
    i = math.floor(q)
    return sorted_values[i] + (q - i) * (sorted_values[math.ceil(q)] - sorted_values[i])


def _bootstrap(counts, shifts, rows, B, seed):
    # The iid person bootstrap is equivalent to multinomial draws from these
    # cells. Keep empty strata in each draw and fail unsupported intervals.
    rng = random.Random(seed)
    cum = list(accumulate(counts))
    n = cum[-1]
    draws = {i: [] for i, row in enumerate(rows) if row["ciStatus"] == "ok"}
    if not draws:
        return
    for _ in range(B):
        replicate = [0] * len(counts)
        for _ in range(n):
            replicate[bisect_right(cum, rng.random() * n)] += 1
        estimates = _estimate(replicate, shifts)
        for i, samples in draws.items():
            if estimates[i] is not None:
                samples.append(estimates[i])
    for i, samples in draws.items():
        row = rows[i]
        row["validReplicates"] = len(samples)
        if len(samples) != B:
            row["ciStatus"] = "unsupported_resample"
            continue
        samples.sort()
        lo, hi = _quantile(samples, .025), _quantile(samples, .975)
        if lo >= hi:
            row["ciStatus"] = "degenerate_ci"
        else:
            row.update(lower95=lo, upper95=hi)


def survey_response(y, x, delta=(math.log(.5), 0., math.log(2)), B=2000,
                    seed=2026, min_cell=10, id=None):
    """Compute coverage, observed risk, standardized risk, sensitivity and bounds.

    Supply a binary outcome (0, 1, None) and a known baseline stratum for each
    eligible independent person. Pass id to check uniqueness. See docs/Response.md
    and docs/Python_response.md for assumptions and scope.
    """
    y = list(y)
    n = len(y)
    if not n or any(v is not None and (not isinstance(v, Real) or v not in (0, 1)) for v in y):
        raise ValueError("Supply a non-empty series of 0, 1 or None.")
    x = _labels(x, n, "stratum")
    if id is not None and len(set(_labels(id, n, "ID"))) != n:
        raise ValueError("Duplicate person ID.")
    for value, lower in ((B, 0), (min_cell, 1), (seed, 0)):
        if type(value) is not int or not lower <= value <= 2147483647:
            raise ValueError("Check B, min_cell and seed.")
    delta = [delta] if isinstance(delta, Real) else list(delta)
    if any(not isinstance(v, Real) or not math.isfinite(v) for v in delta):
        raise ValueError("Use finite log-odds shifts.")
    shifts = sorted({0.0, *(float(v) for v in delta)})
    observed = Counter(zip(x, y))
    strata, counts = [], []
    for level in sorted(set(x), key=lambda v: (isinstance(v, str), v)):
        a, b, m = (observed[level, v] for v in (1, 0, None))
        counts.extend((a, b, m))
        r, size = a + b, a + b + m
        strata.append(dict(stratum=level, target=size, known=r, yes=a, no=b, missing=m,
                           coverage=r/size, respondentRisk=a/r if r else None,
                           weight=size/r if r else None, noSupport=r == 0,
                           logitBoundary=m > 0 and r > 0 and min(a, b) == 0,
                           sparseOutcome=min(a, b) < min_cell))
    pos, neg = sum(counts[::3]), sum(counts[1::3])
    known = pos + neg
    supported = all(s["known"] for s in strata)
    boundary = any(s["logitBoundary"] for s in strata)
    sparse = any(s["sparseOutcome"] for s in strata)
    covered = sum(s["target"] for s in strata if s["known"])
    rate = min(s["coverage"] for s in strata)
    ess = n**2 / sum(s["known"] * s["weight"]**2 for s in strata) if supported else None
    diagnostics = dict(target=n, known=known, coveredTarget=covered/n, minCoverage=rate,
                       maxWeight=max(s["weight"] for s in strata) if supported else None,
                       effectiveN=ess, relativeESS=ess/known if supported else None,
                       supported=supported, B=B, seed=seed, minCell=min_cell)
    bounds = dict(lower=pos/n, upper=(n-neg)/n)
    flags = [msg for flag, msg in (
        (not supported, "uncovered_stratum"), (boundary, "nonzero_delta_undefined"),
        (sparse, "sparse_outcome_cells"), (rate < .2, "low_coverage"),
        (supported and ess/known < .5, "low_relative_ESS"),
        (0 < B < 1000, "too_few_bootstrap_replicates")) if flag]
    reasons = ["sparse_coverage" if min(known, n-known) < min_cell else "ok",
               "no_answers" if not known else "sparse_outcome" if min(pos, neg) < min_cell else "ok"]
    for shift in shifts:
        reasons.append("uncovered_stratum" if not supported else
                       "logit_boundary" if boundary and shift else
                       "sparse_stratum" if sparse else "ok")
    methods = ["coverage", "complete_case"] + [
        "sensitivity" if d else "standardized_MAR" for d in shifts]
    rows = []
    for method, shift, value, reason in zip(methods, [None, None] + shifts,
                                             _estimate(counts, shifts), reasons):
        if reason == "ok" and B < 1000:
            reason = "few_replicates" if B else "disabled"
        rows.append(dict(method=method, delta=shift, estimate=value, lower95=None, upper95=None,
                         validReplicates=None, ciStatus=reason))
    _bootstrap(counts, shifts, rows, B, seed)
    return dict(estimates=rows, strata=strata, diagnostics=diagnostics, bounds=bounds, flags=flags)


def run_example(out_dir):
    """Write estimates for the separate 400-person synthetic example. Return the CSV path."""
    y = [1]*30 + [0]*120 + [None]*50 + [1]*40 + [0]*10 + [None]*150
    rows = survey_response(y, ["A"]*200 + ["B"]*200, id=range(1, 401))["estimates"]
    target = Path(out_dir) / "response_example.csv"
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        for row in rows:
            writer.writerow({key: "NA" if value is None else value for key, value in row.items()})
    return target
