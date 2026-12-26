-- Rule dictionary for the two categorical endpoints. The LOCAL codes are
-- declared in the fixture only. Replace with approved, equivalent site codes.
CREATE TABLE __out__.sq_rules (
 profile text, rule_id text PRIMARY KEY, q_vocab text, q_code text,
 a_vocab text, a_code text, source_code text, interpretation text, locus text,
 UNIQUE(profile,q_vocab,q_code,a_vocab,a_code)
);
INSERT INTO __out__.sq_rules VALUES
('asthma','a1','LOCAL','current_diseases','SNOMED','195967001',NULL,'yes','answer'),
('asthma','a2','LOCAL','current_asthma','LOINC','LA33-6',NULL,'yes','question'),
('asthma','a3','LOCAL','current_asthma','LOINC','LA32-8',NULL,'no','question'),
('asthma','a4','LOCAL','current_asthma','LOINC','LA4489-6',NULL,'unknown','question'),
('asthma','a5','LOCAL','reported_current_asthma',NULL,NULL,NULL,'yes','assertion'),
('asthma','a6','LOCAL','ever_asthma','LOINC','LA33-6',NULL,'history','question'),
('asthma','a7','LOCAL','daughter_history','SNOMED','195967001',NULL,'family','answer'),
('asthma','a8','LOCAL','doctor_ever_told','SNOMED','195967001',NULL,'history','answer'),
('t1dx','t1','T1DX','cgm_binary','LOINC','LA33-6','T1DX0185','yes','question'),
('t1dx','t2','T1DX','cgm_binary','LOINC','LA32-8','T1DX0110','no','question'),
('t1dx','t3','T1DX','cgm_binary','LOINC','LA4489-6','T1DX0179','unknown','question');
DELETE FROM __out__.sq_rules WHERE profile NOT IN (__profiles__);

-- Require unambiguous, active Standard targets. A source answer is an extra check,
-- never a portable substitute for the standard answer.
CREATE TABLE __out__.sq_expected AS
WITH wanted AS (
 SELECT profile,q_vocab voc,q_code code FROM __out__.sq_rules
 UNION SELECT profile,a_vocab,a_code FROM __out__.sq_rules WHERE a_code IS NOT NULL
 UNION SELECT 'phq9','LOINC','44261-6' WHERE 'phq9' IN (__profiles__)
 UNION SELECT 't1dx','T1DX','cgm_use_perc' WHERE 't1dx' IN (__profiles__)
 UNION SELECT 't1dx','UCUM','%' WHERE 't1dx' IN (__profiles__)
)
SELECT w.*, count(c.concept_id) matches,min(c.domain_id) AS domain_id
FROM wanted w LEFT JOIN __voc__.concept c
ON c.vocabulary_id=w.voc AND c.concept_code=w.code AND c.standard_concept='S' AND c.invalid_reason IS NULL
GROUP BY 1,2,3;

CREATE TABLE __out__.sq_t1dx_check AS
SELECT r.rule_id,r.source_code,r.a_code,
 (SELECT count(*) FROM __voc__.concept q
 JOIN __voc__.concept_relationship h ON h.concept_id_1=q.concept_id AND h.relationship_id='Has Answer' AND h.invalid_reason IS NULL
 JOIN __voc__.concept a ON a.concept_id=h.concept_id_2 AND a.vocabulary_id='T1DX' AND a.concept_code=r.source_code AND a.invalid_reason IS NULL
 JOIN __voc__.concept_relationship m ON m.concept_id_1=a.concept_id AND m.relationship_id='Maps to' AND m.invalid_reason IS NULL
 JOIN __voc__.concept v ON v.concept_id=m.concept_id_2 AND v.standard_concept='S' AND v.invalid_reason IS NULL
 WHERE q.vocabulary_id='T1DX' AND q.concept_code=r.q_code
 AND q.standard_concept='S' AND q.invalid_reason IS NULL
 AND v.vocabulary_id=r.a_vocab AND v.concept_code=r.a_code
 AND NOT EXISTS (SELECT 1 FROM __voc__.concept_relationship x WHERE x.concept_id_1=a.concept_id
     AND x.relationship_id='Maps to' AND x.invalid_reason IS NULL AND x.concept_id_2<>v.concept_id)) AS paths
FROM __out__.sq_rules r WHERE r.profile='t1dx';

DO $check$
BEGIN
 IF EXISTS(SELECT 1 FROM __out__.sq_expected WHERE matches<>1)
 THEN RAISE EXCEPTION 'Missing or ambiguous Standard concepts. Check enabled profiles, local codes and vocabulary snapshot.'; END IF;
 IF EXISTS(SELECT 1 FROM __out__.sq_t1dx_check WHERE paths<>1)
 THEN RAISE EXCEPTION 'T1DX expected Has Answer + Maps to path missing or ambiguous'; END IF;
END $check$;

CREATE TABLE __out__.sq_assertion AS
SELECT e.*,r.rule_id,r.locus,
 CASE WHEN quality<>'ok' THEN quality
      WHEN e.source_answer_code IS NOT NULL AND r.source_code IS NOT NULL
           AND e.source_answer_code<>r.source_code THEN 'source_disagreement'
      WHEN r.rule_id IS NOT NULL AND (e.num IS NOT NULL OR
          (r.a_code IS NULL AND coalesce(e.answer_id,0)<>0)) THEN 'ambiguous_value'
      ELSE coalesce(r.interpretation,'unhandled') END AS interpretation
FROM __out__.sq_evidence e LEFT JOIN __out__.sq_rules r
ON e.profile=r.profile AND e.q_vocab=r.q_vocab AND e.q_code=r.q_code
AND ((e.a_vocab=r.a_vocab AND e.a_code=r.a_code) OR
    (r.a_code IS NULL AND coalesce(e.answer_id,0)=0))
WHERE e.profile IN ('asthma','t1dx');

-- Target membership does not depend on answering a question.
CREATE TABLE __out__.sq_binary AS
WITH flags AS (
 SELECT t.profile,t.person_id,t.index_date,
 count(DISTINCT a.admin_id) FILTER(WHERE a.assessed=t.index_date) AS n_forms,
 count(DISTINCT a.admin_id) FILTER(WHERE a.gate='eligible') AS n_ready,
 bool_or(a.gate='eligible' AND s.interpretation='yes') AS pos,
 bool_or(a.gate='eligible' AND s.interpretation='no') AS neg,
 bool_or(a.gate='eligible' AND s.interpretation='unknown') AS unk,
 bool_or(a.gate='eligible' AND s.interpretation IN ('source_disagreement','ambiguous_value')) AS disputed
 FROM __out__.sq_target t LEFT JOIN __out__.sq_admin a USING(profile,person_id)
 LEFT JOIN __out__.sq_assertion s ON s.admin_id=a.admin_id
 WHERE t.profile IN ('asthma','t1dx') AND t.period_count=1
 GROUP BY 1,2,3
)
SELECT *, CASE WHEN n_forms=0 THEN 'no_form' WHEN n_ready=0 THEN 'ineligible_form'
 WHEN disputed OR (pos AND neg) OR (unk AND (pos OR neg)) THEN 'conflict'
 WHEN pos THEN 'yes' WHEN neg THEN 'no' WHEN unk THEN 'unknown'
 ELSE 'no_usable_answer' END AS result FROM flags;

-- Use percentage only for exactly one unambiguous CGM-positive administration.
-- Never attach a different form's percentage just because person/date match.
CREATE TABLE __out__.sq_cgm AS
WITH users AS (
 SELECT b.person_id,count(DISTINCT s.admin_id) n_admin,min(s.admin_id) admin_id
 FROM __out__.sq_binary b JOIN __out__.sq_assertion s USING(profile,person_id)
 WHERE b.profile='t1dx' AND b.result='yes' AND s.gate='eligible' AND s.interpretation='yes'
 GROUP BY 1
), pct AS (
 SELECT admin_id,count(*) n_items,count(DISTINCT num) n_values,min(num) pct,
 bool_and(quality='ok' AND event_domain='Measurement' AND num IS NOT NULL AND num BETWEEN 0 AND 100
          AND coalesce(unit_vocab='UCUM' AND unit_code='%',false)) valid
 FROM __out__.sq_evidence WHERE profile='t1dx' AND q_vocab='T1DX' AND q_code='cgm_use_perc'
 GROUP BY 1
)
SELECT u.person_id, CASE WHEN n_admin=1 THEN u.admin_id END admin_id,
 CASE WHEN n_admin<>1 THEN 'multiple_admins' WHEN p.n_items IS NULL THEN 'missing'
      WHEN NOT valid OR n_values<>1 THEN 'invalid' ELSE 'valid' END AS status,
 CASE WHEN n_admin=1 AND valid AND n_values=1 THEN pct END AS percent_14d
FROM users u LEFT JOIN pct p USING(admin_id);
