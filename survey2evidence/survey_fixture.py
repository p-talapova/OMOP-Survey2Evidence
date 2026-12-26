"""A synthetic questionnaire benchmark with independent pre-encoding labels."""
from __future__ import annotations

import csv
from dataclasses import dataclass
from pathlib import Path
from random import Random
import sqlite3

RESOURCES = Path(__file__).resolve().parent / "study" / "optimizer"
SITES = ("A", "B")
VERSIONS = ("V1", "V2", "V3")
# The data generator and interpretation rules are separate. No observation is
# identified by its answer alone. Codes are fictional and local to this study.
ITEMS = {
    "cgm": ("Current CGM use", "self", "current"),
    "pen": ("Current connected-pen use", "self", "current"),
    "pump": ("Current insulin pump use", "self", "current"),
    "asthma": ("Personal history of asthma", "self", "ever"),
    "family": ("Family history of asthma", "relative", "ever"),
    "smoking": ("Current smoking", "self", "current"),
}
KEYS = tuple(ITEMS)
FORMS = {
    "V1": (("Q1","Q2","Q3","Q4","Q5","Q6"), ("Yes","No","Unknown","Decline")),
    "V2": (("CG","PN","PM","Q4","Q5","TB"), ("Y","N","U","R")),
    "V3": (("S1","S2","S3","H1","H2","L1"), ("1","0","9","8")),
}
STATES = ("yes","no","unknown","refused","skip","missing","conflict")
RESOLVED = ("yes", "no")
# Only pre-existing local *study* tokens can be reused. No OMOP standard IDs.
EXISTING = {("cgm", "yes"): "prior:current-cgm",
            ("pen", "yes"): "prior:current-connected-pen"}

SCHEMA = """
PRAGMA foreign_keys=ON;
CREATE TABLE administration(
    admin_id INTEGER PRIMARY KEY, person_id INTEGER, site TEXT, version TEXT,
    respondent TEXT, assessed INTEGER, available INTEGER CHECK(available>=assessed));
CREATE TABLE instrument(version TEXT, question TEXT, item TEXT,
    PRIMARY KEY(version, question), UNIQUE(version,item));
CREATE TABLE opportunity(admin_id INTEGER REFERENCES administration,
    question TEXT, disposition TEXT, PRIMARY KEY(admin_id,question));
CREATE TABLE observation(observation_id INTEGER PRIMARY KEY, person_id INTEGER,
    admin_id INTEGER, observation_source_value TEXT, value_source_value TEXT,
    FOREIGN KEY(admin_id, observation_source_value) REFERENCES opportunity);
CREATE INDEX event_idx ON observation(admin_id,observation_source_value);
CREATE TABLE answer_rule(site TEXT, version TEXT, question TEXT, raw TEXT, meaning TEXT,
    PRIMARY KEY(site,version,question,raw),
    FOREIGN KEY(version,question) REFERENCES instrument);
"""


@dataclass(frozen=True)
class Finding:
    site: str
    version: str
    pid: int
    item: str
    day: int
    state: str
    admins: tuple[int, ...]
    sources: tuple[int, ...]


def create_fixture(seed=41, people_per_cell=80):
    """Create underlying states before independently encoding local responses."""
    if type(people_per_cell) is not int or people_per_cell < 8:
        raise ValueError("At least eight people per site and form are needed")
    if type(seed) is not int:
        raise ValueError("The synthetic seed must be an integer")
    db = sqlite3.connect(":memory:")
    db.executescript(SCHEMA)
    # Version-specific item and answer mappings are supplied independently of fixtures.
    with (RESOURCES / "dictionary.csv").open(encoding="utf-8", newline="") as stream:
        for row in csv.DictReader(stream):
            v, q, k = row["version"], row["question"], row["item"]
            if (row["subject"],row["period"]) != ITEMS[k][1:]:
                raise ValueError(f"Meaning changed for {v}/{q}. Review before mapping.")
            db.execute("INSERT INTO instrument VALUES (?,?,?)", (v,q,k))
            for site in SITES:
                for state in STATES[:4]:
                    db.execute("INSERT INTO answer_rule VALUES (?,?,?,?,?)",
                               (site,v,q,row[state],state))
    gold = {}
    pid = 0
    for v in VERSIONS:
        questions, codes = FORMS[v]
        for site in SITES:
            rng = Random(f"{seed}/{v}/{site}")
            for n in range(people_per_cell):
                pid += 1
                # Anchor cases guarantee meaningful positive, negative and uncertain tests.
                states = rng.choices(STATES, weights=[34,42,6,4,5,6,3], k=len(KEYS))
                if n < 7:
                    states = [STATES[n]] * len(KEYS)
                if n == 7:
                    states = ["no","yes","no","no","yes","unknown"]
                for key, state in zip(KEYS, states):
                    gold[pid,key] = state
                # Days relative to study entry. The last form is available only at entry.
                for j, (assessed, available) in enumerate([(-70,-69),(-7,-6),(-3,0)]):
                    aid = pid * 10 + j
                    db.execute("INSERT INTO administration VALUES (?,?,?,?,?,?,?)",
                               (aid,pid,site,v,"self",assessed,available))
                    for i, question in enumerate(questions):
                        state = states[i] if j == 1 else ("yes" if j == 0 else "no")
                        status = {"skip":"branch_skip","missing":"unanswered"}.get(state,"answered")
                        db.execute("INSERT INTO opportunity VALUES (?,?,?)", (aid,question,status))
                        if status != "answered":
                            continue
                        values = [0,1] if state=="conflict" else [STATES.index(state)]
                        if j == 1 and n % 11 == 0:
                            values.append(values[0])
                        for idx in values:
                            db.execute("INSERT INTO observation VALUES (NULL,?,?,?,?)",
                                       (pid,aid,question,codes[idx]))
    db.commit()
    return db, gold


def resolve(db, *, version=None):
    """Resolve the latest eligible item within all forms or one selected version."""
    def ids(value):
        return tuple(sorted(int(i) for i in value.split(","))) if value else ()
    rows = db.execute((RESOURCES / "resolve.sql").read_text(encoding="utf-8"),
                      {"index_day": 0, "version": version})
    return [Finding(*r[:6],ids(r[6]),ids(r[7])) for r in rows]


def gap(db):
    """Remove only the V3 self-reported CGM 'yes' mapping at site B."""
    n = db.execute("DELETE FROM answer_rule WHERE site='B' AND version='V3' "
                   "AND question='S1' AND raw='1'").rowcount
    if n != 1:
        raise ValueError("Expected exactly one controlled gap")


def token(item, state):
    if state not in RESOLVED or item not in ITEMS:
        raise ValueError("Only explicit positive/negative self-reports can emit codes")
    return EXISTING.get((item,state), f"local:{item}:{state}")
