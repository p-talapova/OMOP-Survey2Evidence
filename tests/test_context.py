"""Mirrors tests/context.R with additional input, timing and risk-set checks."""

from datetime import date, datetime, timedelta
from unittest import TestCase

from survey2evidence.context import (
    HistoryState, RecordedRisk, Tumor, classify_history, recorded_risk, tumor_link,
)

D = date(2026, 1, 1)


def before(n):
    return D - timedelta(days=n)


class TestHistory(TestCase):
    @staticmethod
    def h(subject="self", kind="ever", answer="yes", available=before(1), **bounds):
        return classify_history(subject, kind, answer, available, D, **bounds)

    def test_history_is_not_a_current_or_confirmed_diagnosis(self):
        self.assertEqual(self.h(), HistoryState("personal_ever"))
        self.assertEqual(self.h(kind="ever_told").label, "personal_ever_told")
        self.assertEqual(self.h(kind="resolved").label, "personal_resolved")
        current = self.h(kind="current")
        self.assertTrue(current.current_positive)
        self.assertFalse(current.independent_diagnosis)

    def test_experiencer(self):
        self.assertEqual(self.h("relative").label, "family_ever_yes")
        self.assertEqual(self.h("relative", "current", "no").label, "family_current_no")
        self.assertEqual(self.h("unknown").label, "unresolved_subject")

    def test_explicit_no_and_missing_statuses(self):
        self.assertEqual(self.h(kind="current", answer="no").label, "explicit_no_current")
        for status in ("unknown", "refused", "skip", "missing"):
            self.assertEqual(self.h(answer=status), HistoryState(status))

    def test_no_future_or_index_day_data(self):
        for t in (None, D, before(-1)):
            self.assertEqual(self.h(available=t).label, "not_available_before_index")

    def test_exact_and_interval(self):
        exact = self.h(kind="episode", earliest=before(3), latest=before(3))
        self.assertEqual(exact.period, "exact")
        self.assertTrue(exact.dated_personal_episode)
        self.assertFalse(exact.independent_diagnosis)
        interval = self.h(kind="episode", earliest=before(4), latest=before(2))
        self.assertEqual(interval.period, "interval")
        self.assertFalse(interval.dated_personal_episode)
        self.assertFalse(self.h(earliest=before(2), latest=before(2)).dated_personal_episode)

    def test_invalid_bounds_are_flagged(self):
        for start, end in ((None, D), (D, None), (before(1), before(2)), (D, D)):
            self.assertEqual(self.h(earliest=start, latest=end).label, "review_dates")
        self.assertEqual(
            self.h(kind="resolved", earliest=before(5), latest=before(-1)).label,
            "review_date_precision",
        )

    def test_invalid_inputs(self):
        for args in ({"kind": "future"}, {"subject": "parent"}, {"answer": "YES"},
                     {"available": datetime(2026, 1, 1)}, {"latest": "2026-01-01"}):
            with self.assertRaises(ValueError):
                self.h(**args)


class TestTumorLink(TestCase):
    rows = [Tumor(1, "A", before(60)), Tumor(1, "B", before(40)), Tumor(2, "A", before(10))]

    def link(self, key, kind, when=before(2), available=D, rows=None):
        return tumor_link(1, key, kind, when, available, D, self.rows if rows is None else rows)

    def test_classified_tumor_records(self):
        self.assertEqual(self.link("A", "clinical_stage"), "linked_clinical_stage")
        self.assertEqual(self.link("B", "pathologic_stage"), "linked_pathologic_stage")
        self.assertEqual(self.link("A", "posttherapy_stage"), "linked_posttherapy_stage")
        self.assertEqual(self.link("B", "metastasis"), "linked_metastasis")

    def test_identity_has_no_date_fallback(self):
        for key in (None, "", "  "):
            self.assertEqual(self.link(key, "recurrence"), "unlinked")
        for rows in (self.rows[1:], self.rows + self.rows[:1]):
            self.assertEqual(self.link("A", "recurrence", rows=rows), "ambiguous_or_missing")

    def test_timing_and_eligibility(self):
        self.assertEqual(self.link("A", "metastasis", available=before(-1)), "not_available")
        self.assertEqual(self.link("A", "metastasis", available=None), "not_available")
        for t in (None, before(-1)):
            self.assertEqual(self.link("A", "clinical_stage", when=t), "review_time")
        self.assertEqual(self.link("A", "recurrence", rows=[Tumor(1, "A", None)]), "review_time")

    def test_recurring_disease_requires_review(self):
        for t in (before(55), before(40)):
            self.assertEqual(self.link("B", "recurrence", t), "review_recurrence")
        self.assertEqual(self.link("A", "recurrence", before(55)), "linked_recurrence")
        self.assertEqual(self.link("A", "new_primary"), "check_registry_multiple_primary_rules")

    def test_keep_person_level(self):
        for kind in ("family", "personal_history", "symptom"):
            self.assertEqual(self.link("A", kind), f"retain_{kind}")

    def test_invalid_input(self):
        with self.assertRaises(ValueError):
            self.link("A", "unsupported")
        with self.assertRaises(ValueError):
            Tumor(None, "A", D)


class TestRecordedRisk(TestCase):
    def test_reference_and_order_invariance(self):
        ids = range(1, 6)
        days = [10, 10, 20, 30, 84]
        status = [1, 2, 0, 1, 0]
        result = recorded_risk(ids, days, status)
        self.assertAlmostEqual(result.recorded, 0.5)
        self.assertAlmostEqual(result.death_first, 0.2)
        self.assertAlmostEqual(result.event_free, 0.3)
        self.assertEqual(result.at_risk_before_horizon, 1)
        self.assertEqual(result, recorded_risk(reversed(ids), reversed(days), reversed(status)))

    def test_ties_at_horizon(self):
        result = recorded_risk([1, 2, 3, 4], [84, 84, 84, 85], [0, 1, 2, 1])
        self.assertEqual(result, RecordedRisk(84, 0.25, 0.25, 0.5, 4))

    def test_no_reports_with_observable_followup(self):
        self.assertEqual(recorded_risk([1, 2], [15, 85], [0, 0]), RecordedRisk(84, 0, 0, 1, 1))

    def test_all_events_observed_before_horizon(self):
        self.assertEqual(recorded_risk([1, 2], [5, 10], [1, 2]), RecordedRisk(84, .5, .5, 0, 0))

    def test_no_support_after_last_censoring(self):
        with self.assertRaisesRegex(ValueError, "risk set"):
            recorded_risk([1, 2], [5, 10], [1, 0])

    def test_invalid_rows(self):
        for ids, days, status in (
            ([], [], []), ([1, 1], [10, 40], [1, 2]), ([1], [84], []),
            ([None], [84], [1]), ([2], [0], [0]), ([1], [float("nan")], [1]),
            ([1], [float("inf")], [0]), ([2], [84], [True]), ([1], [84], [3]),
        ):
            with self.assertRaises(ValueError):
                recorded_risk(ids, days, status)
        with self.assertRaises(ValueError):
            recorded_risk([1], [84], [0], horizon=0)
