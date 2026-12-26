"""Test site-mode SQL only inside run_demo's disposable cluster."""
import csv
import io
from .runner import Protocol, Study, _execute, _render, _parse
from .postgres import psql


def site_checks(env):
    if (env["PGHOST"],env["PGUSER"],env["PGDATABASE"])!=("127.0.0.1","sqdemo","postgres"):
        raise RuntimeError("Synthetic cluster required")
    rows=[]

    def checked(label,result):
        if not result:
            raise AssertionError(label)
        rows.append((label,"TRUE"))

    def run(profile,schema):
        return _execute(Study("synthetic","intake",schema,"synthetic",(profile,)),
                        Protocol.default(),env)[0]

    def rejects(fragment):
        try:
            run("t1dx","test_broken")
        except RuntimeError as exc:
            return fragment in str(exc)
        return False

    audit=_render("sql/answer_audit.sql",{"voc":"synthetic"})
    paths=psql(f"CREATE TABLE pilot.review AS {audit}\n"
               "COPY (SELECT source_code,question_count FROM pilot.review ORDER BY source_code)"
               " TO STDOUT WITH CSV;\n",env).strip().splitlines()
    checked("reuse across two test questions",len(paths)==3 and all(r.endswith(",2") for r in paths))
    for profile in ("t1dx","phq9","asthma","items"):
        data=run(profile,"test_"+profile)
        counts=_parse(data["counts"])
        checked(profile+" profile alone",len(counts)==3 and counts[0]["persons"]=="12")
        if profile=="phq9":
            checked("strict domain catches three Measurement rows",
                    sum(int(r["n"]) for r in _parse(data["audit"]) if r["category"]=="domain_mismatch")==3)
    psql("UPDATE synthetic.observation SET person_id=5 WHERE observation_id=21;",env)
    checked("person mismatch stops run",rejects("another person"))
    psql("UPDATE synthetic.observation SET person_id=1 WHERE observation_id=21;\n"
         "UPDATE synthetic.concept_relationship SET invalid_reason='D' WHERE concept_id_1=2100000111;",env)
    checked("broken T1DX path stops run",rejects("T1DX expected"))
    psql("UPDATE synthetic.concept_relationship SET invalid_reason=NULL;",env)
    checked("rollback leaves schema available",bool(run("t1dx","test_broken")["metrics"]))
    checked("existing schema is protected",rejects("already exists"))
    try:
        run("t1dx","invalid;")
    except ValueError:
        checked("invalid identifier rejected",True)
    else:
        raise AssertionError("Invalid schema accepted")
    out=io.StringIO(newline="")
    writer=csv.writer(out,lineterminator="\n")
    writer.writerow(["test","passed"])
    writer.writerows(rows)
    return out.getvalue()
