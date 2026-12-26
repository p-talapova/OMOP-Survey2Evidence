CREATE TABLE pilot.sq_tests AS
WITH a AS (SELECT * FROM pilot.sq_binary WHERE profile='asthma'),
 c AS (SELECT * FROM pilot.sq_binary WHERE profile='t1dx'),
 p AS (SELECT * FROM pilot.sq_pair)
SELECT test_id, label, coalesce(ok,false) AS passed FROM (VALUES
(1,'List + direct response count once',(SELECT count(*)=1 FROM a WHERE person_id=1 AND result='yes')),
(2,'Question carries the meaning',(SELECT result='yes' FROM a WHERE person_id=2)),
(3,'Explicit no retained',(SELECT result='no' FROM a WHERE person_id=3)),
(4,'Ever, family and clinician-told excluded',(SELECT count(*)=3 FROM a WHERE person_id IN (4,5,6) AND result='no_usable_answer')),
(5,'Precoordinated self-report',(SELECT result='yes' FROM a WHERE person_id=7)),
(6,'Contradictory answers unresolved',(SELECT result='conflict' FROM a WHERE person_id=8)),
(7,'Proxy and revised instrument excluded',(SELECT count(*)=2 FROM a WHERE person_id IN (9,10) AND result='ineligible_form')),
(8,'Structural skip separate from no form',(SELECT count(*)=1 FROM pilot.sq_admin WHERE gate='skipped') AND (SELECT result='no_form' FROM a WHERE person_id=12)),
(9,'Pen yes does not override CGM no',(SELECT result='no' FROM c WHERE person_id=2)),
(10,'Pen only does not imply CGM',(SELECT result='no_usable_answer' FROM c WHERE person_id=6)),
(11,'Unknown stays unknown',(SELECT result='unknown' FROM c WHERE person_id=3)),
(12,'Source and mapped answer conflict',(SELECT result='conflict' FROM c WHERE person_id=8)),
(13,'CGM valid and known denominators',(SELECT n=3 AND denominator=4 FROM pilot.sq_metrics WHERE profile='t1dx' AND metric='positive_among_known')),
(14,'Typed IDs do not collide',(SELECT count(*)=2 FROM pilot.sq_evidence WHERE event_id=21)),
(15,'CGM percent from same form',(SELECT percent_14d=85 FROM pilot.sq_cgm WHERE person_id=1)),
(16,'No cross-form percentage',(SELECT status='missing' FROM pilot.sq_cgm WHERE person_id=4)),
(17,'Out of range percentage rejected',(SELECT status='invalid' FROM pilot.sq_cgm WHERE person_id=7)),
(18,'Dual capture of same score',(SELECT n_records=2 AND score=14 FROM pilot.sq_scores WHERE admin_id=301)),
(19,'Equidistant follow-ups prefer earlier',(SELECT follow_score=10 AND change=-4 FROM p WHERE person_id=1)),
(20,'Inclusive lower bounds',(SELECT change=3 FROM p WHERE person_id=2)),
(21,'Above 27 and fractional scores excluded',(SELECT count(*)=2 FROM pilot.sq_scores WHERE status='invalid')),
(22,'Conflicting days excluded',(SELECT follow_score IS NULL FROM p WHERE person_id=4)),
(23,'Late baseline unavailable at index',(SELECT baseline_score IS NULL FROM p WHERE person_id=5)),
(24,'Outside both windows',(SELECT baseline_score IS NULL AND follow_score IS NULL FROM p WHERE person_id=6)),
(25,'Discordant copies in one form',(SELECT status='conflict' FROM pilot.sq_scores WHERE admin_id=315)),
(26,'Latest baseline and 120 day zero',(SELECT change=-10 AND follow_score=0 FROM p WHERE person_id=8)),
(27,'Outside observation period',(SELECT follow_score IS NULL AND NOT full_window FROM p WHERE person_id=9)),
(28,'Day zero excluded as baseline',(SELECT baseline_score IS NULL FROM p WHERE person_id=10)),
(29,'Paired mean change',(SELECT n=3 AND denominator=12 AND estimate=-3.6667 FROM pilot.sq_metrics WHERE metric='mean_change_paired')),
(30,'Unobserved persons excluded',(SELECT count(*)=0 FROM pilot.sq_candidates WHERE subject_id=13)),
(31,'Cohort templates equal candidate multiset',NOT EXISTS ((SELECT * FROM pilot.sq_candidates EXCEPT ALL SELECT * FROM pilot.portable_cohort) UNION ALL (SELECT * FROM pilot.portable_cohort EXCEPT ALL SELECT * FROM pilot.sq_candidates))),
(32,'All eighteen cohorts represented',(SELECT count(*)=18 AND min(persons)>0 FROM pilot.sq_counts)),
(33,'No survey association used as corroboration',(SELECT count(*)=3 FROM pilot.sq_candidates WHERE cohort_definition_id=101)),
(34,'Three unambiguous T1DX value paths',(SELECT count(*)=3 AND min(paths)=1 FROM pilot.sq_t1dx_check))
,(35,'Linked copies never independent',(SELECT count(*)=3 FROM pilot.sq_clinical WHERE status='linked_copy')),
(36,'Unapproved report source excluded',(SELECT NOT recorded FROM pilot.sq_concordance WHERE person_id=2)),
(37,'Two diagnosis rows count as one person',(SELECT independent_records=2 FROM pilot.sq_concordance WHERE person_id=1)),
(38,'Complete B cohort including nonresponse',(SELECT array_agg(subject_id ORDER BY subject_id)=ARRAY[1,3,12]::bigint[] FROM pilot.sq_candidates WHERE cohort_definition_id=103)),
(39,'Intersection and union',(SELECT persons=1 FROM pilot.sq_counts WHERE cohort_id=104) AND (SELECT persons=5 FROM pilot.sq_counts WHERE cohort_id=105)),
(40,'Prior record with explicit no',(SELECT subject_id=3 FROM pilot.sq_candidates WHERE cohort_definition_id=106)),
(41,'Same day and day minus 366 excluded',(SELECT count(*)=2 FROM pilot.sq_clinical WHERE status='outside_lookback')),
(42,'Three association levels preserved',(SELECT count(DISTINCT link_level)=3 FROM pilot.sq_trace)),
(43,'All primary Q and A rows retained',(SELECT sum(records)=(SELECT count(*) FROM pilot.sq_evidence) FROM pilot.sq_items)),
(44,'Bounds independent of missingness model',(SELECT estimate=0.2500 FROM pilot.sq_metrics WHERE profile='t1dx' AND metric='yes_lower_bound') AND (SELECT estimate=0.9167 FROM pilot.sq_metrics WHERE profile='t1dx' AND metric='yes_upper_bound'))
,(45,'Multiselect counted as one item slot',(SELECT responses=2 AND state='answered' FROM pilot.sq_opportunity WHERE admin_id=401)),
(46,'Partially completed form can contribute an item',(SELECT persons=2 FROM pilot.sq_counts WHERE cohort_id=401)),
(47,'Repeat two does not borrow repeat one',(SELECT responses=0 AND state='unanswered' FROM pilot.sq_opportunity WHERE admin_id=402 AND repeat_no=2)),
(48,'Branch skip with response flagged',(SELECT state='route_conflict' FROM pilot.sq_opportunity WHERE admin_id=407)),
(49,'Answer without fact is unverified',(SELECT state='answer_unverified' FROM pilot.sq_opportunity WHERE admin_id=405)),
(50,'Empty branch differs from refusal',(SELECT count(DISTINCT state)=2 FROM pilot.sq_opportunity WHERE admin_id IN (403,404)))
) q(test_id,label,ok);
DO $test$
DECLARE fails text;
BEGIN
 SELECT string_agg(label,', ') INTO fails FROM pilot.sq_tests WHERE NOT passed;
 IF fails IS NOT NULL THEN RAISE EXCEPTION 'Regression failed %',fails; END IF;
END $test$;
