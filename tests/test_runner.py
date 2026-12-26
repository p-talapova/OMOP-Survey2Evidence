import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from dataclasses import replace
from survey2evidence import Protocol, Study, cohort_sql, run_site, run_hades
from survey2evidence.runner import _plan, _synthetic, BASE


ENV={"SQ_CDM_SCHEMA":"cdm","SQ_INPUT_SCHEMA":"intake","SQ_STUDY_SCHEMA":"site_1",
     "SQ_PROFILES":"t1dx,phq9","PGHOST":"example.invalid","PGDATABASE":"study","PGUSER":"example"}


class RunnerTest(unittest.TestCase):
    def test_demo_defaults(self):
        self.assertEqual(len(_synthetic().cohort_ids()),18)
        self.assertFalse(Protocol.default().allow_off_domain_score)
        self.assertEqual(Protocol.default().score_threshold,10)

    def test_profiles_and_sql(self):
        with patch.dict(os.environ,ENV,clear=True):
            spec=Study.from_env()
            self.assertEqual(spec.cohort_ids(),[200,201,202,300,301,302])
            sql=_plan(spec,Protocol.default())
            self.assertNotIn("condition_occurrence_id",sql)
            self.assertNotIn("pilot.",sql)
            self.assertNotIn("sqdemo",sql)
            self.assertIn("CREATE SCHEMA site_1;",sql)
            self.assertNotRegex(sql,r"__[a-z]+__")

    def test_prevent_invalid_identifiers(self):
        for value in ("cdm; DROP TABLE foo","PG", "pg_temp","a.b","", "x"*58,"foo\n"):
            with self.assertRaises(ValueError):
                replace(_synthetic(),output=value)
        for value in ("intake","synthetic"):
            with self.assertRaises(ValueError):
                replace(_synthetic(),output=value)

    def test_protocol_windows(self):
        for values in ({"baseline_end":0},{"follow_target":150},{"score_threshold":28},
                       {"follow_end":12.5},{"score_threshold":True},{"allow_off_domain_score":1}):
            with self.assertRaises(ValueError):
                replace(Protocol.default(),**values)

    def test_reject_profiles(self):
        for p in ((),("items","items"),("t1dx;","items"),("phq9",)):
            with self.assertRaises(ValueError):
                replace(_synthetic(),profiles=p)

    def test_selected_profiles_are_frozen(self):
        profiles=["items"]
        spec=Study("cdm","intake","study","cdm",profiles)
        profiles.append("asthma")
        self.assertEqual(spec.profiles,("items",))
        self.assertEqual(spec.cohort_ids(),[400,401,402])

    def test_empty_site_env(self):
        with patch.dict(os.environ,{},clear=True):
            with self.assertRaises(ValueError):
                run_site()
            with self.assertRaises(ValueError):
                run_hades()

    def test_existing_local_folder(self):
        with patch.dict(os.environ,ENV,clear=True), tempfile.TemporaryDirectory() as tmp:
            (Path(tmp)/"site_1").mkdir()
            with patch("survey2evidence.runner._execute") as execute:
                with self.assertRaises(FileExistsError):
                    run_site(output_root=tmp)
                execute.assert_not_called()

    def test_reserve_before_sql_and_release_empty_folder_on_failure(self):
        with patch.dict(os.environ,ENV,clear=True), tempfile.TemporaryDirectory() as tmp:
            folder=Path(tmp)/"site_1"
            def fail(*args):
                self.assertTrue(folder.is_dir())
                raise RuntimeError("fixture failure")
            with patch("survey2evidence.runner._execute",side_effect=fail):
                with self.assertRaisesRegex(RuntimeError,"fixture failure"):
                    run_site(output_root=tmp)
            self.assertFalse(folder.exists())

    def test_invalid_output_root_stops_before_sql(self):
        with patch.dict(os.environ,ENV,clear=True), tempfile.TemporaryDirectory() as tmp:
            blocked=Path(tmp)/"file"
            blocked.touch()
            with patch("survey2evidence.runner._execute") as execute:
                with self.assertRaises(OSError):
                    run_site(output_root=blocked)
                execute.assert_not_called()

    def test_hades_template(self):
        sql=cohort_sql("output_schema",103)
        self.assertIn("@cohort_database_schema.@cohort_table",sql)
        self.assertIn("output_schema.sq_candidates WHERE cohort_definition_id = 103;",sql)
        for value in (False,"13",0,-1,2**31):
            with self.assertRaises(ValueError):
                cohort_sql("test",value)

    def test_hades_step_is_explicit(self):
        e=dict(ENV,PGPASSWORD="fixture",DATABASECONNECTOR_JAR_FOLDER="fixture")
        with patch.dict(os.environ,e,clear=True), patch("survey2evidence.runner.tool",return_value="Rscript"), \
             patch("survey2evidence.runner.subprocess.run") as invoke:
            invoke.return_value.returncode=0
            self.assertEqual(run_hades(),0)
            self.assertEqual(invoke.call_args.args[0],["Rscript","run.R","hades"])
            self.assertEqual(invoke.call_args.kwargs["cwd"],BASE)

    def test_never_target_external_schemas_with_fixtures(self):
        with patch.dict(os.environ,ENV,clear=True):
            with self.assertRaises(ValueError):
                _plan(Study.from_env(),Protocol.default(),demo=True)
