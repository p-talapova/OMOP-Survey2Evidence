"""Exact representation optimization on a fixed synthetic survey benchmark.

The raw item layer is retained in every policy. A policy chooses which signed
survey assertions a code-only consumer can see. All clinical meanings stay fixed.
"""
from __future__ import annotations

from collections import Counter, defaultdict
from dataclasses import dataclass
from pathlib import Path
import csv
import json

from .survey_fixture import (EXISTING, ITEMS, KEYS, RESOLVED, RESOURCES, SITES, STATES,
                             create_fixture, gap, resolve, token)

# A leading minus requires explicit denial. Conjunction uses three-valued logic.
QUERIES = [(meta[0], (key,)) for key, meta in ITEMS.items()] + [
    ("CGM with a connected pen", ("cgm", "pen")),
    ("CGM without a connected pen", ("cgm", "-pen")),
    ("CGM with an insulin pump", ("cgm", "pump")),
    ("Connected pen without a pump", ("pen", "-pump")),
    ("Personal and family asthma history", ("asthma", "family")),
    ("Personal asthma history with current smoking", ("asthma", "smoking")),
]
WORKLOADS = ("sql", "codes", "mixed")


def outcome(states, terms):
    """Classify one query. A decisive false conjunct excludes the person."""
    uncertain = False
    for literal in terms:
        state = states[literal.lstrip("-")]
        if state not in RESOLVED:
            uncertain = True
        elif (state == "yes") == literal.startswith("-"):
            return "negative"
    return "unresolved" if uncertain else "positive"


def reference_partition(people, truth, terms):
    """Independent oracle using set operations on pre-encoding labels."""
    positive, negative = set(people), set()
    for term in terms:
        key = term.lstrip("-")
        required, excluded = ("no","yes") if term.startswith("-") else ("yes","no")
        positive &= {pid for pid in people if truth[pid,key] == required}
        negative |= {pid for pid in people if truth[pid,key] == excluded}
    return positive, negative, set(people) - positive - negative


@dataclass(frozen=True)
class Assertion:
    pid: int
    code: str
    day: int
    admins: tuple[int, ...]
    sources: tuple[int, ...]


def materialize(rows, selected):
    """Retain all evidence links on one signed event per person and selected item."""
    # Validation and membership checks must see the same items, even for iterators.
    selected = frozenset(selected)
    if not selected.issubset(ITEMS):
        raise ValueError("Unknown assertion")
    seen = set()
    for row in rows:
        if (row.pid,row.item) in seen:
            raise ValueError("Duplicate person and assertion")
        seen.add((row.pid,row.item))
        if row.item in selected and row.state in RESOLVED:
            if not row.sources or not row.admins or row.day >= 0:
                raise ValueError("Missing pre-index provenance")
            yield Assertion(row.pid,token(row.item,row.state),row.day,row.admins,row.sources)


def evaluate(rows, truth):
    """Execute both consumers and check exact partitions, per site and query.

    Supply the complete independent reference for this phase. Dropping a whole
    participant must not shrink the denominator used to judge both consumers.
    A fully populated cache is computed once. Each policy projects this cache
    onto selected items. Independent, per-item materialization makes this exact.
    """
    rows = tuple(rows)
    pairs, codes, people = defaultdict(dict), defaultdict(set), defaultdict(set)
    for row in rows:
        if (row.pid, row.item) not in truth:
            raise ValueError("Unexpected person or item in survey denominator")
        pairs[row.pid][row.item] = row.state
        people[row.site].add(row.pid)
    if (set(people) != set(SITES) or len(pairs) * len(KEYS) != len(truth)
            or any(r.keys() != ITEMS.keys() for r in pairs.values())):
        raise ValueError("Incomplete survey denominator")
    if sum(map(len, people.values())) != len(pairs):
        raise ValueError("A benchmark participant cannot span multiple sites")
    for event in materialize(rows, KEYS):
        codes[event.pid].add(event.code)
    code_states = {}
    for pid in pairs:
        code_states[pid] = {}
        for key in KEYS:
            hits = [s for s in RESOLVED if token(key,s) in codes[pid]]
            if len(hits) > 1:
                raise ValueError("Conflicting signed assertions")
            code_states[pid][key] = hits[0] if hits else "unresolved"
    audit = []
    for site in SITES:
        for name, terms in QUERIES:
            expected = reference_partition(people[site],truth,terms)
            observed = []
            for consumer in (pairs,code_states):
                states = defaultdict(set)
                for pid in people[site]:
                    states[outcome(consumer[pid],terms)].add(pid)
                observed.append(tuple(states[k] for k in ("positive","negative","unresolved")))
            if observed[0] != observed[1]:
                raise ValueError("Derived codes changed the evidential meaning")
            audit.append({"site":site, "query":name, "requires":tuple(t.lstrip("-") for t in terms),
                          "exact":expected == observed[0],
                          "positive":len(observed[0][0]), "negative":len(observed[0][1]),
                          "unresolved":len(observed[0][2]),
                          "misclassified":sum(len(a-b) for a,b in zip(expected,observed[0]))})
    return audit


def scores(audit, selected):
    sql = sum(row["exact"] for row in audit)
    codes = sum(row["exact"] and set(row["requires"]) <= selected for row in audit)
    return {"sql":sql, "codes":codes, "mixed":sql+codes}


def scenario(rows, gold):
    reasons = Counter(r.state for r in rows)
    incorrect = [r for r in rows if gold[r.pid,r.item] != r.state]
    return {"reasons":{k:reasons[k] for k in (*STATES,"unmapped")},
            "exact_items":[k for k in KEYS if all(r.item != k for r in incorrect)],
            "correct":len(rows)-len(incorrect), "total":len(rows)}


def objectives(p, workload):
    return (-p["score"][workload],p["new_codes"],p["rule_edits"],p["rows"])


def pareto(policies, workload):
    """All efficient policy IDs, retaining exact ties across four objectives."""
    seen = []
    for p in sorted(policies,key=lambda p:objectives(p,workload)):
        point = objectives(p,workload)
        if not any(prev != point and all(a <= b for a,b in zip(prev,point))
                   for prev,_ in seen):
            seen.append((point,p["id"]))
    return [pid for _,pid in seen]


def select(policies, budget, workload="mixed"):
    if workload not in WORKLOADS or type(budget) is not int or budget < 0:
        raise ValueError("Specify a workload and a non-negative integer concept budget")
    return min((p for p in policies if p["new_codes"] <= budget),
               key=lambda p:(*objectives(p,workload),p["id"]))


def fit(db, development, gold):
    """Fit only on V1/V2. The rule-change proxy counts revised emitter bindings."""
    development = tuple(development)
    if any(r.version not in ("V1","V2") for r in development):
        raise ValueError("Do not fit policies on V3")
    audit = evaluate(development,gold)
    if not all(r["exact"] for r in audit) or scenario(development,gold)["correct"] != len(development):
        raise ValueError("The development dictionary fails the independent source oracle")
    bindings = {v:{k:q for k,q in db.execute(
        "SELECT item,question FROM instrument WHERE version=?", (v,))} for v in ("V1","V2")}
    counts = Counter(r.item for r in development if r.state in RESOLVED)
    details = []
    for key in KEYS:
        # One signed binding for each normalized yes/no when its source item changes.
        details.append({"key":key,"label":ITEMS[key][0],"subject":ITEMS[key][1],
                        "new_codes":sum((key,s) not in EXISTING for s in RESOLVED),
                        "rule_edits":2*int(bindings["V1"][key] != bindings["V2"][key]),
                        "rows":counts[key]})
    policies = []
    for mask in range(1 << len(KEYS)):
        items = [item for i,item in enumerate(details) if mask & (1 << i)]
        selected = [x["key"] for x in items]
        costs = {m:sum(x[m] for x in items) for m in ("new_codes","rule_edits","rows")}
        policies.append({"id":mask,"selected":selected,**costs,
                         "score":scores(audit,set(selected))})
    return details, policies, audit


def _experiment(seed, people_per_cell, budget):
    if type(budget) is not int or not 0 <= budget <= 10:
        raise ValueError('Use a concept limit from 0 through 10')
    db, truth = create_fixture(seed,people_per_cell)
    try:
        complete = resolve(db)
        if {(r.pid,r.item) for r in complete} != set(truth):
            raise ValueError("Opportunity roster does not match the independent denominator")
        dev = [r for r in complete if r.version != "V3"]
        test = [r for r in complete if r.version == "V3"]
        dev_gold = {(r.pid,r.item):truth[r.pid,r.item] for r in dev}
        items, policies, audit = fit(db,dev,dev_gold)
        fronts = {w:pareto(policies,w) for w in WORKLOADS}
        # The choice and its tie-breaks are frozen before any holdout score is used.
        choice = select(policies,budget)
        gap(db)
        # Each fixture participant has one version. Only the V3 dictionary changed.
        stressed = resolve(db, version="V3")
        scenarios = {"complete":test,"gap":stressed}
        test_gold = {key:state for key,state in truth.items() if key not in dev_gold}
        checks = {k:evaluate(v,test_gold) for k,v in scenarios.items()}
        for p in policies:
            p["valid"] = {k:scores(v,set(p["selected"])) for k,v in checks.items()}
        size = len(SITES)*len(QUERIES)
        data = {"seed":seed, "n_people":len(truth)//len(KEYS), "n_sites":len(SITES),
                "default_budget":budget, "selection_id":choice["id"], "items":items,
                "queries":[{"name":name,"requires":[t.lstrip("-") for t in terms],
                            "terms":terms} for name,terms in QUERIES],
                "policies":policies, "frontier":fronts,
                "max_score":{"sql":size,"codes":size,"mixed":2*size},
                "scenarios":{k:scenario(v,truth) for k,v in scenarios.items()}}
        for k, evidence in checks.items():
            data["scenarios"][k]["query_audit"] = evidence
        return data, {"development":audit,**checks}, complete, stressed
    finally:
        db.close()


def benchmark(seed=41, people_per_cell=80, budget=4):
    """Return the aggregate dashboard model. No external tables are accessed."""
    return _experiment(seed,people_per_cell,budget)[0]


def write_csv(path, rows):
    with path.open("w",encoding="utf-8",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=list(rows[0]),lineterminator="\n")
        writer.writeheader()
        for row in rows:
            writer.writerow({k:"|".join(map(str,v)) if isinstance(v,(list,tuple)) else v
                             for k,v in row.items()})


def run_optimizer(output="results/optimizer", *, seed=41, people_per_cell=80, budget=4):
    """Write an offline report, machine-readable policies, and synthetic audits."""
    data, audits, original, stressed = _experiment(seed,people_per_cell,budget)
    dest = Path(output)
    dest.mkdir(parents=True,exist_ok=True)
    policies = []
    for p in data["policies"]:
        row = {k:p[k] for k in ("id","selected","new_codes","rule_edits","rows")}
        for w in WORKLOADS:
            row["efficient_"+w] = p["id"] in data["frontier"][w]
            row["dev_"+w] = p["score"][w]
            for k in ("complete","gap"):
                row[k+"_"+w] = p["valid"][k][w]
        policies.append(row)
    write_csv(dest/"policies.csv",policies)
    chosen = data["policies"][data["selection_id"]]
    write_csv(dest/"query_audit.csv",[
        {"phase":phase,**r,"selected_supports_code_query":set(r["requires"])<=set(chosen["selected"])}
        for phase, rows in audits.items() for r in rows])
    write_csv(dest/"synthetic_lineage.csv",[
        {"phase":phase,"person_id":r.pid,"site":r.site,"form":r.version,
         "item":r.item,"subject":ITEMS[r.item][1],"period":ITEMS[r.item][2],
         "state":r.state,"day":r.day,"admin_ids":r.admins,"observation_ids":r.sources,
         "selected_code":token(r.item,r.state) if r.state in RESOLVED and r.item in chosen["selected"] else ""}
        for phase,rows in [("original",original),("V3_gap",stressed)] for r in rows])
    write_csv(dest/"bindings.csv",[
        {"item":key,"polarity":s,"study_token":token(key,s),"reused":(key,s) in EXISTING,
         "selected":key in chosen["selected"]} for key in KEYS for s in RESOLVED])
    model = json.dumps(data,ensure_ascii=True,separators=(",",":"))
    (dest/"benchmark.json").write_text(model,encoding="utf-8")
    html = (RESOURCES/"report.html").read_text(encoding="utf-8")
    if html.count("__SURVEY_DATA__") != 1:
        raise RuntimeError("Missing or duplicate HTML payload")
    (dest/"Survey2Evidence_Optimizer.html").write_text(
        html.replace("__SURVEY_DATA__",model.replace("<","\\u003c")),encoding="utf-8")
    return data
