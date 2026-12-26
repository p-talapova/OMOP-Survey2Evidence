-- Exact SNOMED asthma concept for the technical pilot. For a research study
-- substitute a reviewed, frozen condition concept set incl. approved descendants.
DO $check$
BEGIN
 IF (SELECT count(*) FROM __voc__.concept WHERE vocabulary_id='SNOMED' AND concept_code='195967001'
     AND invalid_reason IS NULL AND standard_concept='S' AND domain_id='Condition')<>1
 THEN RAISE EXCEPTION 'Expected one active Standard asthma concept'; END IF;
 IF EXISTS (
   SELECT 1 FROM __in__.associated_event x
   JOIN __out__.sq_admin a USING(admin_id)
   LEFT JOIN __out__.sq_evidence e USING(admin_id,event_domain,event_id)
   LEFT JOIN __cdm__.condition_occurrence c ON c.condition_occurrence_id=x.related_id
   WHERE x.related_domain='Condition' AND (e.event_id IS NULL OR c.person_id IS DISTINCT FROM a.person_id)
 ) THEN RAISE EXCEPTION 'Unresolved or cross-person condition link'; END IF;
 IF NOT EXISTS (SELECT 1 FROM __in__.approved_condition_type WHERE independent)
 THEN RAISE EXCEPTION 'Approve independent source types or disable the clinical comparison'; END IF;
END $check$;
CREATE TABLE __out__.sq_clinical AS
SELECT b.person_id,b.index_date,c.condition_occurrence_id,c.condition_start_date,
 CASE WHEN EXISTS (SELECT 1 FROM __in__.associated_event l
                   WHERE l.related_domain='Condition' AND l.related_id=c.condition_occurrence_id)
      THEN 'linked_copy'
      WHEN NOT EXISTS (SELECT 1 FROM __in__.approved_condition_type z
                       WHERE z.independent AND z.condition_type_concept_id=c.condition_type_concept_id)
      THEN 'unapproved_origin'
      WHEN c.condition_start_date NOT BETWEEN b.index_date-365 AND b.index_date-1 THEN 'outside_lookback'
      WHEN t.start_date>b.index_date-365 THEN 'incomplete_lookback'
      ELSE 'independent' END status
FROM __out__.sq_binary b JOIN __out__.sq_target t USING(profile,person_id,index_date)
JOIN __cdm__.condition_occurrence c ON c.person_id=b.person_id
JOIN __voc__.concept v ON v.concept_id=c.condition_concept_id
WHERE b.profile='asthma' AND v.vocabulary_id='SNOMED' AND v.concept_code='195967001'
AND v.standard_concept='S' AND v.invalid_reason IS NULL
AND c.condition_start_date BETWEEN t.start_date AND b.index_date;
INSERT INTO __out__.sq_event_flow
SELECT status,count(DISTINCT person_id),count(*) FROM __out__.sq_clinical GROUP BY 1;
INSERT INTO __out__.sq_concordance
SELECT b.person_id,b.index_date,b.result,count(c.condition_occurrence_id)>0,
 count(c.condition_occurrence_id),max(c.condition_start_date)
FROM __out__.sq_binary b JOIN __out__.sq_target t USING(profile,person_id,index_date)
LEFT JOIN __out__.sq_clinical c ON c.person_id=b.person_id AND c.status='independent'
WHERE b.profile='asthma' AND t.start_date<=b.index_date-365
GROUP BY 1,2,3;
