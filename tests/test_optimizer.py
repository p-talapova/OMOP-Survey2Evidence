import itertools
import json
from dataclasses import replace
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase

from survey2evidence import benchmark, run_optimizer
from survey2evidence.survey_fixture import KEYS, RESOLVED, create_fixture, gap, resolve, token
from survey2evidence.representation_optimizer import (
    WORKLOADS, evaluate, fit, materialize, outcome, pareto, select,
)


class Interpretation(TestCase):
    def setUp(self):
        self.db,self.truth=create_fixture(people_per_cell=8)
        self.addCleanup(self.db.close)
        self.rows=resolve(self.db)

    def test_independent_preencoding_labels(self):
        self.assertEqual(len(self.rows), 2*3*8*6)
        self.assertEqual({(r.pid,r.item):r.state for r in self.rows}, self.truth)

    def test_question_and_subject(self):
        cases={r.item:r.state for r in self.rows if r.pid==8}
        self.assertEqual((cases["pen"], cases["cgm"]), ("yes","no"))
        self.assertEqual((cases["family"], cases["asthma"]), ("yes","no"))
        self.assertNotEqual(token("asthma","yes"),token("family","yes"))

    def test_temporal_fallback_is_forbidden(self):
        # Older Yes cannot replace a missing or skipped item on the latest form.
        self.assertEqual({r.state for r in self.rows if r.pid==6}, {"missing"})
        self.assertEqual({r.state for r in self.rows if r.pid==5}, {"skip"})
        self.assertTrue(all(r.day==-7 for r in self.rows))
        self.assertTrue(all(a%10==1 for r in self.rows for a in r.admins))

    def test_conflicts_unknown_and_refusals_do_not_emit(self):
        for i,state in [(3,"unknown"),(4,"refused"),(7,"conflict")]:
            sample=[r for r in self.rows if r.pid==i]
            self.assertEqual({r.state for r in sample},{state})
            self.assertEqual(list(materialize(sample,KEYS)),[])

    def test_duplicates_linked_and_collapsed(self):
        selected=[r for r in self.rows if r.pid==1 and r.item=="cgm"]
        assertions=list(materialize(selected,["cgm"]))
        self.assertEqual(len(assertions),1)
        self.assertEqual(len(assertions[0].sources),2)
        self.assertEqual(assertions[0].admins,(11,))
        with self.assertRaises(ValueError):
            list(materialize(selected*2,KEYS))

    def test_provenance_required(self):
        with self.assertRaises(ValueError):
            list(materialize([replace(self.rows[0],sources=())],KEYS))
        with self.assertRaises(ValueError):
            token("family","skip")

    def test_unverified_context_cannot_emit_signed_self_reports(self):
        # Every item for the first participant would otherwise be affirmative.
        self.db.execute("UPDATE administration SET respondent=NULL WHERE admin_id=11")
        self.db.execute("UPDATE opportunity SET disposition=NULL WHERE admin_id=21 AND question='Q1'")
        self.db.execute("UPDATE opportunity SET disposition='other' WHERE admin_id=21 AND question='Q2'")
        affected = [r for r in resolve(self.db)
                    if r.pid == 1 or (r.pid == 2 and r.item in ('cgm', 'pen'))]
        self.assertEqual(len(affected), 8)
        self.assertEqual({r.state for r in affected}, {"unmapped"})
        self.assertEqual(list(materialize(affected, KEYS)), [])

    def test_missing_participant_cannot_earn_full_credit(self):
        with self.assertRaisesRegex(ValueError, "denominator"):
            evaluate([r for r in self.rows if r.pid != 1], self.truth)

    def test_participant_cannot_be_counted_at_two_sites(self):
        rows = [replace(r, site="B") if r.pid == 1 and r.item == "pen" else r
                for r in self.rows]
        with self.assertRaisesRegex(ValueError, "multiple sites"):
            evaluate(rows, self.truth)

    def test_iterators_preserve_evidence_and_query_scores(self):
        selected = ("cgm", "family")
        self.assertEqual(list(materialize(self.rows, iter(selected))),
                         list(materialize(self.rows, selected)))
        self.assertEqual(evaluate(iter(self.rows), self.truth), evaluate(self.rows, self.truth))

    def test_holdout_replay_matches_full_resolution(self):
        gap(self.db)
        self.assertEqual(resolve(self.db, version="V3"),
                         [r for r in resolve(self.db) if r.version == "V3"])

    def test_unknown_after_partial_dictionary(self):
        before=list(self.db.execute("SELECT * FROM observation"))
        gap(self.db)
        rows=resolve(self.db)
        bad=[r for r in rows if r.state=="unmapped"]
        self.assertTrue(bad)
        self.assertTrue(all((r.item,r.site,r.version)==("cgm","B","V3") for r in bad))
        self.assertEqual(list(materialize(bad,KEYS)),[])
        self.assertEqual(before,list(self.db.execute("SELECT * FROM observation")))

    def test_no_holdout_fitting(self):
        with self.assertRaises(ValueError):
            fit(self.db,self.rows,self.truth)

    def test_mislabelled_data_block_selection(self):
        self.db.execute("UPDATE answer_rule SET meaning='no' WHERE site='A' AND version='V1' AND raw='Yes'")
        dev=[r for r in resolve(self.db) if r.version!="V3"]
        gold = {(r.pid,r.item): self.truth[r.pid,r.item] for r in dev}
        with self.assertRaisesRegex(ValueError, "development dictionary"):
            fit(self.db,dev,gold)

    def test_three_valued_joint_phenotype(self):
        terms=("cgm","-pen")
        self.assertEqual(outcome({"cgm":"yes","pen":"no"},terms),"positive")
        self.assertEqual(outcome({"cgm":"yes","pen":"missing"},terms),"unresolved")
        self.assertEqual(outcome({"cgm":"no","pen":"missing"},terms),"negative")
        self.assertEqual(outcome({"cgm":"unknown","pen":"yes"},terms),"negative")

    def test_projection_equivalent_to_direct_materialization(self):
        all_signed=list(materialize(self.rows,KEYS))
        for mask in range(64):
            subset=[k for i,k in enumerate(KEYS) if mask & (1<<i)]
            allowed={token(k,s) for k,s in itertools.product(subset,RESOLVED)}
            self.assertEqual(list(materialize(self.rows,subset)),
                             [a for a in all_signed if a.code in allowed])


class Optimization(TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=benchmark()
        cls.p=cls.data["policies"]

    def test_reference_results(self):
        self.assertEqual(len(self.p),64)
        self.assertEqual(self.data["n_people"],480)
        self.assertEqual(self.data["scenarios"]["complete"]["correct"],960)
        self.assertEqual(self.data["scenarios"]["gap"]["correct"],938)
        chosen=select(self.p,4)
        self.assertEqual(chosen["selected"],["cgm","pen","pump"])
        self.assertEqual(chosen["score"],{"sql":24,"codes":14,"mixed":38})
        self.assertEqual(chosen["valid"]["gap"]["mixed"],30)
        self.assertEqual(self.p[-1]["new_codes"],10)

    def test_workload_can_change_winner(self):
        self.assertEqual(select(self.p,10,"sql")["id"],0)
        self.assertEqual(select(self.p,10,"codes")["id"],63)
        self.assertEqual(select(self.p,0,"mixed")["id"],0)
        self.assertTrue(all(p["valid"]["complete"]["sql"]==24 for p in self.p))
        self.assertEqual(self.p[0]["valid"]["complete"]["codes"],0)

    def test_pareto_independent_oracle(self):
        for w in WORKLOADS:
            def dominates(a,b):
                diffs=[a["score"][w]-b["score"][w]] + [
                    b[m]-a[m] for m in ("rows","new_codes","rule_edits")]
                return min(diffs)>=0 and max(diffs)>0
            expected={p["id"] for p in self.p if not any(dominates(q,p) for q in self.p)}
            self.assertEqual(set(pareto(self.p,w)),expected)
            for budget in range(11):
                chosen=select(self.p,budget,w)
                self.assertIn(chosen["id"],expected)
                self.assertLessEqual(chosen["new_codes"],budget)

    def test_tie_preservation_and_freezing(self):
        duplicate={**self.p[0],"id":100}
        self.assertEqual(set(pareto([duplicate,self.p[0]],"mixed")),{0,100})
        mutated=[{**p,"valid":{}} for p in self.p]
        self.assertEqual(select(mutated,4)["id"],self.data["selection_id"])

    def test_invalid_input(self):
        for kw in ({"people_per_cell":7},{"budget":-1},{"budget":11},{"budget":True}):
            with self.assertRaises(ValueError):
                benchmark(**kw)

    def test_reproducibility_and_exports(self):
        with TemporaryDirectory() as output:
            data=run_optimizer(output,seed=77,people_per_cell=9,budget=3)
            self.assertEqual(data,benchmark(seed=77,people_per_cell=9,budget=3))
            folder=Path(output)
            self.assertEqual(json.loads((folder/"benchmark.json").read_text())["n_people"],54)
            html=(folder/"Survey2Evidence_Optimizer.html").read_text(encoding="utf8")
            self.assertNotIn("__SURVEY_DATA__",html)
            self.assertNotIn("observation_ids",html)
            self.assertEqual(len((folder/"policies.csv").read_text().splitlines()),65)
