"""Optional synthetic PostgreSQL edge cases. Set SQ_TEST_POSTGRES=1 to run."""
from dataclasses import replace
import os
import unittest

from survey2evidence.postgres import demo_cluster, psql
from survey2evidence.runner import Protocol, _execute, _synthetic


@unittest.skipUnless(os.getenv("SQ_TEST_POSTGRES")=="1", "requires PostgreSQL tools")
class PostgresRegression(unittest.TestCase):
    def test_site_projection_and_ambiguous_numbers(self):
        with demo_cluster() as env:
            spec=_synthetic()
            protocol=replace(Protocol.default(),allow_off_domain_score=True)
            _execute(spec,protocol,env,demo=True)
            # Additional columns present in a site's views are outside the contract.
            # Simulate an explicit unknown accompanying two valid-looking numbers.
            psql("""
                ALTER TABLE intake.target ADD COLUMN private_note text;
                ALTER TABLE intake.administration ADD COLUMN private_note text;
                ALTER TABLE intake.link ADD COLUMN private_note text;
                ALTER TABLE intake.item_opportunity ADD COLUMN private_note text;
                UPDATE synthetic.measurement SET value_as_concept_id=45877986
                WHERE measurement_id=21;
                UPDATE synthetic.observation SET value_as_concept_id=45877986
                WHERE observation_id=102;
                UPDATE synthetic.observation SET value_as_concept_id=0
                WHERE observation_id=119;
            """,env)
            _execute(replace(spec,output="review"),protocol,env)
            result=psql("""
                COPY (
                  SELECT
                    (SELECT count(*) FROM information_schema.columns
                     WHERE table_schema='review' AND column_name='private_note'),
                    (SELECT count(*) FROM review.sq_evidence WHERE quality='ambiguous_numeric'),
                    (SELECT status FROM review.sq_cgm WHERE person_id=1),
                    (SELECT status FROM review.sq_scores WHERE admin_id=302),
                    (SELECT score FROM review.sq_scores WHERE admin_id=319)
                ) TO STDOUT WITH CSV;
            """,env)
            self.assertEqual(result.strip(),"0,2,invalid,invalid,0")
