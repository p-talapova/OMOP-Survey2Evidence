-- Only project contract fields. A site may keep additional private columns
-- in its source views that should never be copied to the study schema.
CREATE TABLE __out__.sq_target AS
SELECT t.profile,t.person_id,t.index_date,op.n AS period_count,op.start_date,op.end_date
FROM __in__.target t
CROSS JOIN LATERAL (
  SELECT count(*) n, min(observation_period_start_date) start_date,
         max(observation_period_end_date) end_date
  FROM __cdm__.observation_period o
  WHERE t.person_id=o.person_id
    AND t.index_date BETWEEN o.observation_period_start_date AND o.observation_period_end_date
) op
WHERE t.profile IN (__profiles__);
ALTER TABLE __out__.sq_target ADD PRIMARY KEY(profile,person_id);

-- Require a nonempty target for each explicitly selected profile.
DO $check$
BEGIN
 IF EXISTS (SELECT 1 FROM unnest(ARRAY[__profiles__]) p
            WHERE NOT EXISTS (SELECT 1 FROM __out__.sq_target t
                              WHERE t.profile=p AND t.period_count=1))
 THEN RAISE EXCEPTION 'No eligible index population for an enabled profile'; END IF;
 IF EXISTS (SELECT 1 FROM __in__.link l GROUP BY event_domain,event_id HAVING count(*)>1)
 OR EXISTS (SELECT 1 FROM __in__.link l LEFT JOIN __in__.administration a USING(admin_id)
            WHERE a.admin_id IS NULL OR l.event_domain NOT IN ('Observation','Measurement'))
 THEN RAISE EXCEPTION 'Duplicate, unsupported or unlinked source event'; END IF;
END $check$;

CREATE TABLE __out__.sq_admin AS
SELECT a.admin_id,a.profile,a.person_id,a.form_version,a.respondent,a.status,
       a.assessed,a.available,t.index_date,t.start_date,t.end_date,
  CASE WHEN period_count<>1 THEN 'no_unique_period'
       WHEN a.assessed NOT BETWEEN t.start_date AND t.end_date THEN 'outside_period'
       WHEN a.available<a.assessed OR a.available IS NULL THEN 'bad_time'
       WHEN a.profile='items' AND (a.assessed<>t.index_date OR a.available>t.index_date) THEN 'off_index'
       WHEN a.profile='items' THEN CASE WHEN a.status='complete' THEN 'eligible' ELSE a.status END
       WHEN a.form_version<>CASE a.profile WHEN 'phq9' THEN 'PHQ9' WHEN 't1dx' THEN 'T1DX-v1' ELSE 'ASTHMA-v1' END THEN 'version'
       WHEN a.status<>'complete' THEN a.status
       WHEN a.respondent<>'self' AND NOT (a.profile='t1dx' AND a.respondent='registry') THEN 'respondent'
       WHEN a.profile<>'phq9' AND (a.assessed<>t.index_date OR a.available>t.index_date) THEN 'off_index'
       ELSE 'eligible' END AS gate
FROM __in__.administration a JOIN __out__.sq_target t USING(profile,person_id);
ALTER TABLE __out__.sq_admin ADD PRIMARY KEY(admin_id);

CREATE TABLE __out__.sq_evidence AS
WITH events AS (
 SELECT l.admin_id,l.event_domain,l.event_id,l.source_answer_code,l.repeat_no,
        o.person_id event_person,o.observation_date event_date,
        o.observation_concept_id item_id,o.value_as_concept_id answer_id,
        o.value_as_number num,o.unit_concept_id unit_id
 FROM __in__.link l LEFT JOIN __cdm__.observation o ON o.observation_id=l.event_id
 WHERE l.event_domain='Observation'
 UNION ALL
 SELECT l.admin_id,l.event_domain,l.event_id,l.source_answer_code,l.repeat_no,
        m.person_id,m.measurement_date,m.measurement_concept_id,
        m.value_as_concept_id,m.value_as_number,m.unit_concept_id
 FROM __in__.link l LEFT JOIN __cdm__.measurement m ON m.measurement_id=l.event_id
 WHERE l.event_domain='Measurement'
)
SELECT a.profile,a.person_id,a.assessed,a.available,a.gate,e.*,
       q.vocabulary_id q_vocab,q.concept_code q_code,q.domain_id expected_domain,
       v.vocabulary_id a_vocab,v.concept_code a_code,
       u.vocabulary_id unit_vocab,u.concept_code unit_code,
       CASE WHEN e.event_person IS DISTINCT FROM a.person_id THEN 'bad_person_or_missing_event'
            WHEN e.event_date IS DISTINCT FROM a.assessed THEN 'date_mismatch'
            WHEN q.concept_id IS NULL OR q.invalid_reason IS NOT NULL
                 OR q.standard_concept IS DISTINCT FROM 'S' THEN 'bad_question'
            WHEN q.domain_id<>e.event_domain AND NOT
                 (__allow__ AND a.profile='phq9' AND q.vocabulary_id='LOINC' AND q.concept_code='44261-6')
                 THEN 'domain_mismatch'
            WHEN coalesce(e.answer_id,0)<>0 AND
                 (v.concept_id IS NULL OR v.invalid_reason IS NOT NULL OR v.standard_concept IS DISTINCT FROM 'S')
                 THEN 'bad_answer'
            -- A numerical endpoint accompanied by a coded answer (such as
            -- "unknown") requires review, even when the number is in range.
            WHEN e.num IS NOT NULL AND coalesce(e.answer_id,0)<>0 AND
                 ((a.profile='phq9' AND q.vocabulary_id='LOINC' AND q.concept_code='44261-6')
                  OR (a.profile='t1dx' AND q.vocabulary_id='T1DX' AND q.concept_code='cgm_use_perc'))
                 THEN 'ambiguous_numeric'
            ELSE 'ok' END AS quality
FROM events e JOIN __out__.sq_admin a USING(admin_id)
LEFT JOIN __voc__.concept q ON q.concept_id=e.item_id
LEFT JOIN __voc__.concept v ON v.concept_id=e.answer_id
LEFT JOIN __voc__.concept u ON u.concept_id=e.unit_id AND u.invalid_reason IS NULL AND u.standard_concept='S';
ALTER TABLE __out__.sq_evidence ADD PRIMARY KEY(event_domain,event_id);
-- Match the full routing key used for each opportunity in 06_items.
CREATE INDEX ON __out__.sq_evidence(admin_id,item_id,repeat_no);

-- A broken person join is a hard failure, even when the numeric IDs are shared by domains.
DO $check$
BEGIN
 IF EXISTS (SELECT 1 FROM __out__.sq_evidence WHERE quality='bad_person_or_missing_event')
 THEN RAISE EXCEPTION 'A linked event belongs to another person or does not exist'; END IF;
END $check$;
