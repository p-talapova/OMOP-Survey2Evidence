"""Cross-check the offline TrialFrontier 0.1 synthetic study.

Run from the Survey2Evidence checkout with a trusted, extracted TrialFrontier
source directory. Neither project needs to be installed. This is a fixture
adapter, not a generic OMOP database reader.
"""
import argparse
import csv
from datetime import date, timedelta
from pathlib import Path
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from survey2evidence.survey_fixture import SCHEMA, resolve, token
from survey2evidence.representation_optimizer import benchmark, materialize


def run(trial, syn, output):
    model = benchmark()
    chosen = model["policies"][model["selection_id"]]
    if "cgm" not in chosen["selected"]:
        raise ValueError("The selected code-only policy lacks CGM support")
    sites = syn.read_csv("sites.csv")
    versions = {s["site"]:s["form"] for s in sites}
    src = syn.generate(sites, seed=17)
    db = sqlite3.connect(":memory:")
    db.executescript(SCHEMA)
    results = []
    try:
        # The base roster is supplied by the trial's independent age, continuous
        # observation and diagnosis rules. Discard its answer states until parity QA.
        roster = [(s,p) for s,p,_ in syn.prescreen(src,True)]
        index = syn.CUTOFF + timedelta(days=1)
        db.executemany("INSERT INTO instrument VALUES (?,?,?)",
                       [(v,spec[0],"cgm") for v,spec in syn.FORMS.items()])
        for site, pid in roster:
            version = versions[site]
            question = syn.FORMS[version][0]
            answers = src.execute(
                "SELECT observation_id,observation_date,value_source_value FROM observation "
                "WHERE person_id=? AND observation_source_value=? AND observation_date BETWEEN ? AND ?",
                (pid,question,syn.day(89),syn.day(0))).fetchall()
            # One opportunity in this specific demo, per-person ID also used as admin ID.
            if len(answers)>1:
                raise ValueError("This adapter expects at most one CGM observation")
            day = (date.fromisoformat(answers[0][1])-index).days if answers else -1
            db.execute("INSERT INTO administration VALUES (?,?,?,?,?,?,?)",
                       (pid,pid,site,version,"self",day,day))
            db.execute("INSERT INTO opportunity VALUES (?,?,?)",
                       (pid,question,"answered" if answers else "unanswered"))
            for oid,_,value in answers:
                db.execute("INSERT INTO observation VALUES (?,?,?,?,?)",(oid,pid,pid,question,value))
        for both in (False,True):
            db.execute("DELETE FROM answer_rule")
            for site,version in versions.items():
                if version=="v1" or both:
                    question, _, answers = syn.FORMS[version]
                    db.executemany("INSERT INTO answer_rule VALUES (?,?,?,?,?)",
                        [(site,version,question,v,s) for v,s in zip(answers,("yes","no","unknown"))])
            rows = resolve(db)
            pairs = [(r.site,r.pid,r.state) for r in rows]
            if sorted(pairs) != sorted(syn.prescreen(src,both)):
                raise ValueError("Source-pair mismatch with TrialFrontier")
            for policy in (model["policies"][0], chosen, model["policies"][-1]):
                records = pairs
                if policy["selected"]:
                    signed = {event.pid:event.code for event in materialize(rows,policy["selected"])}
                    records = [(r.site,r.pid,"yes" if signed.get(r.pid)==token("cgm","yes")
                                else "no" if signed.get(r.pid)==token("cgm","no")
                                else "unknown") for r in rows]
                    if {p for _,p,s in records if s=="yes"} != {p for _,p,s in pairs if s=="yes"}:
                        raise ValueError("Different CGM candidate sets")
                summaries = trial.summarize(sites,records)
                plans = trial.enumerate_plans(summaries)
                best = trial.frontier(plans,110000,3)[-1]
                results.append({"mapping":"V1+V2" if both else "V1",
                                "policy_id":policy["id"],"base":len(records),
                                "yes":sum(s["yes"] for s in summaries),
                                "sites":"+".join(best["sites"]),
                                "cost_eur":best["cost"],"reach":best["reach"]})
    finally:
        db.close()
        src.close()
    output.parent.mkdir(exist_ok=True,parents=True)
    with output.open("w",newline="",encoding="utf-8") as h:
        writer=csv.DictWriter(h,fieldnames=list(results[0]),lineterminator="\n")
        writer.writeheader()
        writer.writerows(results)
    return results


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trial_root",type=Path,help="Trusted TrialFrontier 0.1 source directory")
    parser.add_argument("--output",type=Path,default=ROOT/"results"/"trialfrontier.csv")
    args=parser.parse_args()
    if not all((args.trial_root/p).is_file() for p in ("trial.py","synthetic.py","sql/prescreen.sql")):
        parser.error("Expected the TrialFrontier source directory")
    sys.path.insert(0,str(args.trial_root.resolve()))
    import trial
    import synthetic
    for record in run(trial,synthetic,args.output):
        print(record)
