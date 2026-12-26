"""Checks for independent person-level binary response analysis."""
import csv
import math
from pathlib import Path
import random
import tempfile
import unittest

from survey2evidence.response import run_example, survey_response


class ResponseTest(unittest.TestCase):
    def test_reference_csv_and_local_rng(self):
        state = random.getstate()
        ref = Path(__file__).resolve().parents[1] / "results/demo/response_example.csv"
        with ref.open(encoding="utf-8", newline="") as file:
            expected = list(csv.DictReader(file))
        with tempfile.TemporaryDirectory() as temp:
            path = run_example(temp)
            self.assertEqual(path, Path(temp) / "response_example.csv")
            with path.open(encoding="utf-8", newline="") as file:
                actual = list(csv.DictReader(file))
            self.assertEqual(random.getstate(), state)
            saved = path.read_bytes()
            self.assertEqual(run_example(temp).read_bytes(), saved)
        self.assertEqual(len(actual), 5)
        self.assertEqual(len(actual), len(expected))
        for row, ref_row in zip(actual, expected):
            self.assertEqual(list(row), list(ref_row))
            for key in ("method", "ciStatus", "validReplicates"):
                self.assertEqual(row[key], ref_row[key])
            if ref_row["delta"] == "NA":
                self.assertEqual(row["delta"], "NA")
            else:
                self.assertAlmostEqual(float(row["delta"]), float(ref_row["delta"]), places=12)
            self.assertAlmostEqual(float(row["estimate"]), float(ref_row["estimate"]), places=12)
            for key in ("lower95", "upper95"):
                # Independent random streams. Only compare to Monte Carlo tolerance.
                self.assertAlmostEqual(float(row[key]), float(ref_row[key]), delta=.02)
            self.assertLess(float(row["lower95"]), float(row["estimate"]))
            self.assertLess(float(row["estimate"]), float(row["upper95"]))

    def test_worked_example(self):
        y = [1]*30 + [0]*120 + [None]*50 + [1]*40 + [0]*10 + [None]*150
        d = survey_response(y, ["A"]*200 + ["B"]*200, id=range(400), B=0)
        self.assertEqual(d["bounds"], {"lower": .175, "upper": .675})
        self.assertAlmostEqual(d["diagnostics"]["effectiveN"], 150)
        self.assertEqual(d["diagnostics"]["minCoverage"], .25)
        self.assertEqual(d["diagnostics"]["maxWeight"], 4)
        for row, point in zip(d["estimates"], [.5, .35, (70+50/9+150*2/3)/400, .5, .55]):
            self.assertAlmostEqual(row["estimate"], point)
            self.assertEqual(row["ciStatus"], "disabled")

    def test_uncovered_stratum(self):
        d = survey_response([0, 1, None], ["a", "a", "b"])
        self.assertFalse(d["diagnostics"]["supported"])
        self.assertEqual(d["diagnostics"]["coveredTarget"], 2/3)
        self.assertEqual(d["bounds"], {"lower": 1/3, "upper": 2/3})
        for row in d["estimates"][2:]:
            self.assertIsNone(row["estimate"])
            self.assertEqual(row["ciStatus"], "uncovered_stratum")

    def test_missing_and_complete(self):
        d = survey_response([None]*5, [1]*5)
        self.assertEqual(d["bounds"], {"lower": 0, "upper": 1})
        self.assertIsNone(d["estimates"][1]["estimate"])
        self.assertEqual(d["estimates"][1]["ciStatus"], "no_answers")
        d = survey_response([False, True], [1, 2])
        self.assertEqual([r["estimate"] for r in d["estimates"]], [1, .5, .5, .5, .5])
        self.assertEqual(d["bounds"], {"lower": .5, "upper": .5})

    def test_boundary(self):
        d = survey_response([1, None, 1], [1]*3)
        self.assertEqual(d["estimates"][3]["estimate"], 1)
        self.assertIn("nonzero_delta_undefined", d["flags"])
        for i in (2, 4):
            self.assertIsNone(d["estimates"][i]["estimate"])
            self.assertEqual(d["estimates"][i]["ciStatus"], "logit_boundary")
        self.assertTrue(all(r["lower95"] is None for r in d["estimates"]))

    def test_support_in_resamples(self):
        d = survey_response([1, 0, None]*2, ["a", "b"]*3, min_cell=1, B=1000)
        row = d["estimates"][3]
        self.assertEqual(row["ciStatus"], "unsupported_resample")
        self.assertLess(row["validReplicates"], 1000)
        self.assertIsNone(row["lower95"])

    def test_single_stratum_and_shifts(self):
        d = survey_response([1, 0, None]*50, ["a"]*150, B=1000)
        self.assertEqual(d["estimates"][3]["estimate"], .5)
        self.assertTrue(all(row["ciStatus"] == "ok" for row in d["estimates"]))
        d = survey_response([1, 0, None]*50, ["a"]*150, delta=[1000, -1000, 1000], B=1)
        self.assertEqual([row["estimate"] for row in d["estimates"][2:]], [1/3, .5, 2/3])
        self.assertIn("too_few_bootstrap_replicates", d["flags"])
        self.assertEqual(d["estimates"][3]["ciStatus"], "few_replicates")

    def test_invalid_inputs(self):
        for y, x, kwargs in (
            ([], [], {}), ([1, 2], [1, 2], {}), ([math.nan], [1], {}),
            ([1, 0], ["a", None], {}), ([1], [" "], {}), ([1], [math.inf], {}),
            ([1], [1, 2], {}), ([1, 0], [1, 2], {"id": [3, 3]}),
            ([1], [1], {"delta": math.inf}), ([1], [1], {"B": -1}),
            ([1], [1], {"seed": -1}), ([1], [1], {"min_cell": 0}),
        ):
            with self.subTest(y=y, x=x, kwargs=kwargs), self.assertRaises(ValueError):
                survey_response(y, x, **kwargs)


if __name__ == "__main__":
    unittest.main()
