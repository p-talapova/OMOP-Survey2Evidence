"""Study rules for curated histories, verified tumor keys and first reports.

Dates are calendar dates in the site's defined time zone. Callers must resolve
timestamps, raw questionnaire labels, registry identifiers and event ties before
applying the rules. No function changes the clinical database.
"""

from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass, field
from datetime import date, datetime
from math import isfinite
from numbers import Integral, Real

Identifier = int | str


def _date(value: date | None, name: str, *, required: bool = False) -> None:
    if value is None and not required:
        return
    if not isinstance(value, date) or isinstance(value, datetime):
        raise ValueError(f"{name} must be a calendar date")


def _identifier(value: Identifier, name: str) -> None:
    if isinstance(value, bool) or not isinstance(value, (str, Integral)):
        raise ValueError(f"{name} must be a string or integer identifier")
    if isinstance(value, str) and not value.strip():
        raise ValueError(f"{name} cannot be blank")


@dataclass(frozen=True, slots=True)
class HistoryState:
    """Classification of a report. Even a dated report remains self-report."""

    label: str
    period: str = "unplaced"
    current_positive: bool = False
    dated_personal_episode: bool = False
    independent_diagnosis: bool = field(default=False, init=False)


def classify_history(
    subject: str,
    construct: str,
    answer: str,
    available: date | None,
    index: date,
    earliest: date | None = None,
    latest: date | None = None,
) -> HistoryState:
    """Classify one structured statement for a strictly pre-index analysis.

    The subject is the person described. A positive "current" statement refers
    to the assessment date. Optional bounds form a closed interval for a past
    personal event. An "episode" with equal bounds has an exact reported date.
    This function never infers onset, clinical confirmation or continued disease.
    """
    if subject not in ("self", "relative", "unknown"):
        raise ValueError("Unrecognized subject")
    if construct not in ("current", "ever", "ever_told", "resolved", "episode"):
        raise ValueError("Unrecognized construct")
    if answer not in ("yes", "no", "unknown", "refused", "skip", "missing"):
        raise ValueError("Unrecognized answer")
    _date(index, "index", required=True)
    _date(available, "available")
    _date(earliest, "earliest")
    _date(latest, "latest")

    if available is None or available >= index:
        return HistoryState("not_available_before_index")
    if subject == "unknown":
        return HistoryState("unresolved_subject")
    if answer not in ("yes", "no"):
        return HistoryState(answer)
    if subject == "relative":
        return HistoryState(f"family_{construct}_{answer}")
    if answer == "no":
        return HistoryState(f"explicit_no_{construct}")
    if construct == "current":
        return HistoryState("current_at_assessment", current_positive=True)

    label = f"personal_{construct}"
    if earliest is None and latest is None:
        return HistoryState(label)
    if earliest is None or latest is None or earliest > latest or earliest > available:
        return HistoryState("review_dates")
    if latest > available:
        return HistoryState("review_date_precision")
    exact = earliest == latest
    return HistoryState(
        label,
        period="exact" if exact else "interval",
        dated_personal_episode=construct == "episode" and exact,
    )


@dataclass(frozen=True, slots=True)
class Tumor:
    """One registry entry. Namespace the tumor key by registry before use."""

    person: Identifier
    tumor_key: Identifier
    diagnosed: date | None

    def __post_init__(self) -> None:
        _identifier(self.person, "person")
        _identifier(self.tumor_key, "tumor_key")
        _date(self.diagnosed, "diagnosed")


def tumor_link(
    person: Identifier,
    tumor_key: Identifier | None,
    kind: str,
    when: date | None,
    available: date | None,
    landmark: date,
    tumors: Iterable[Tumor],
) -> str:
    """Check the link for a previously classified observation at a landmark.

    The landmark is inclusive. The caller provides a verified crosswalk as of
    that date. Missing or nonunique keys are never repaired by date proximity.
    A linked label validates only identity and the specified timing checks.
    New primaries require a separate registry decision.
    """
    _identifier(person, "person")
    _date(when, "when")
    _date(available, "available")
    _date(landmark, "landmark", required=True)
    retain = ("family", "personal_history", "symptom")
    if kind not in retain + (
        "clinical_stage", "pathologic_stage", "posttherapy_stage",
        "recurrence", "metastasis", "new_primary",
    ):
        raise ValueError("Unrecognized observation kind")
    if available is None or available > landmark:
        return "not_available"
    if kind in retain:
        return f"retain_{kind}"
    if tumor_key is None or isinstance(tumor_key, str) and not tumor_key.strip():
        return "unlinked"
    _identifier(tumor_key, "tumor_key")
    matched = None
    for tumor in tumors:
        if not isinstance(tumor, Tumor):
            raise ValueError("Expected Tumor objects")
        if tumor.person == person and tumor.tumor_key == tumor_key:
            if matched is not None:
                return "ambiguous_or_missing"
            matched = tumor
    if matched is None:
        return "ambiguous_or_missing"
    if when is None or when > available or matched.diagnosed is None:
        return "review_time"
    if kind == "recurrence" and when <= matched.diagnosed:
        return "review_recurrence"
    if kind == "new_primary":
        return "check_registry_multiple_primary_rules"
    return f"linked_{kind}"


@dataclass(frozen=True, slots=True)
class RecordedRisk:
    """Cumulative incidences, event-free probability and risk set just before day."""

    day: float
    recorded: float
    death_first: float
    event_free: float
    at_risk_before_horizon: int


def _positive_time(value: float, name: str) -> None:
    if (isinstance(value, bool) or not isinstance(value, Real)
            or not isfinite(value) or value <= 0):
        raise ValueError(f"{name} must be finite and positive")


def recorded_risk(
    ids: Iterable[Identifier],
    day: Iterable[float],
    status: Iterable[int],
    horizon: float = 84,
) -> RecordedRisk:
    """Aalen-Johansen point estimate for a first recorded threshold crossing.

    Pass one record per person at risk at day zero. Status 0 denotes censoring,
    1 the first qualifying report and 2 death before that report. The caller
    resolves same-person event ties. Censoring follows events at the same time
    across people. Assumes independent censoring and no delayed entry. The
    outcome is documented reporting, with no inference about symptom onset.
    """
    _positive_time(horizon, "horizon")
    if any(isinstance(seq, (str, bytes)) for seq in (ids, day, status)):
        raise ValueError("Expected three sequences of observations")
    seen: set[Identifier] = set()
    totals: dict[float, list[int]] = {}
    at_horizon = 0
    for person, t, code in zip(ids, day, status, strict=True):
        _identifier(person, "person")
        if person in seen:
            raise ValueError("Only one record per person is allowed")
        seen.add(person)
        _positive_time(t, "day")
        if isinstance(code, bool) or not isinstance(code, Real) or code not in (0, 1, 2):
            raise ValueError("status must be 0, 1 or 2")
        if t >= horizon:
            at_horizon += 1
        if t <= horizon:
            totals.setdefault(t, [0, 0, 0])[int(code)] += 1
    if not seen:
        raise ValueError("At least one person is required")

    at_risk = len(seen)
    survival = 1.0
    reported = death = 0.0
    for t in sorted(totals):
        censored, first, died = totals[t]
        reported += survival * first / at_risk
        death += survival * died / at_risk
        survival *= 1 - (first + died) / at_risk
        at_risk -= first + died + censored
    if not at_horizon and survival > 1e-12:
        raise ValueError("No observed risk set through the horizon")
    return RecordedRisk(horizon, reported, death, survival, at_horizon)
