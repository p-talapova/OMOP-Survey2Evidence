"""Compare the two independent runners. The two inputs are strictly synthetic."""
import argparse
from collections import Counter
from pathlib import Path
import csv
import json
import math

base = Path(__file__).resolve().parents[1]/"results"
r = base/"demo"
py = base/"python_demo"


def read(path):
    with path.open(encoding="utf-8-sig",newline="") as fp:
        return list(csv.reader(fp))


def compare(a,b):
    one,two=read(a),read(b)
    if one[0]!=two[0] or Counter(map(tuple,one[1:]))!=Counter(map(tuple,two[1:])):
        raise AssertionError(f"Mismatch in {a.name}")
    return len(one)-1


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fresh-r", action="store_true", help="Use results/r_check from compare_reference.R")
    fresh = parser.parse_args().fresh_r
    if fresh:
        r = base/"r_check"
    rows=compare((r if fresh else base)/"r_synthetic_cohort.csv",py/"synthetic_cohort.csv")
    names=("metrics","counts","audit","agreement","completion","items","event_flow","expected",
           "tests","site_checks","t1dx_check")
    checks={k:compare(r/(k+".csv"),py/(k+".csv")) for k in names}
    lhs,rhs=read(r/"response_example.csv"),read(py/"response_example.csv")
    if len(lhs)!=6 or len(rhs)!=6 or lhs[0]!=rhs[0]:
        raise AssertionError("Unexpected response analysis layout")
    for a,b in zip(lhs[1:],rhs[1:]):
        same_delta = a[1]==b[1] or math.isclose(float(a[1]),float(b[1]),abs_tol=1e-12)
        if not (same_delta and a[0]==b[0] and a[5:]==b[5:] and
                math.isclose(float(a[2]),float(b[2]),abs_tol=1e-12)):
            raise AssertionError(f"Response analysis differs for {a[0]}")
    delta=max(abs(float(a[i])-float(b[i])) for a,b in zip(lhs[1:],rhs[1:]) for i in (3,4))
    summary={"synthetic_only":True,"r_reference":"regenerated" if fresh else "frozen","cohort_records_matched":rows,
             "cohort_fields":["cohort_definition_id","subject_id","cohort_start_date","cohort_end_date"],
             "matched_rows_by_table":checks,"response_estimates_matched":5,
             "maximum_bootstrap_ci_endpoint_difference_pp":round(delta*100,4),
             "bootstrap_note":"R and Python use different random number generators.",
             "hades_packages_executed":False}
    print(json.dumps(summary,indent=2))
    (base/"parity.json").write_text(json.dumps(summary,indent=2)+"\n",encoding="utf8")
