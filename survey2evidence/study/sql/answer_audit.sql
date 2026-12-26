-- Read only. Replace __voc__ with your vocabulary schema.
-- Count source identities separately from the number of questions reusing each.
-- Worklist only. No inferred deprecation or merge.
WITH answer_paths AS (
 SELECT a.vocabulary_id AS source_vocabulary,a.concept_id AS source_id,a.concept_code AS source_code,
        a.standard_concept, v.concept_code AS loinc_code,v.concept_id AS target_id
 FROM __voc__.concept v
 JOIN __voc__.concept_relationship m ON m.concept_id_2=v.concept_id AND m.relationship_id='Maps to' AND m.invalid_reason IS NULL
 JOIN __voc__.concept a ON a.concept_id=m.concept_id_1 AND a.invalid_reason IS NULL
 WHERE v.vocabulary_id='LOINC' AND v.concept_code IN ('LA33-6','LA32-8','LA4489-6')
 AND v.standard_concept='S' AND v.invalid_reason IS NULL
), reuse AS (
 SELECT ap.*,count(DISTINCT q.concept_id) question_count,
        count(DISTINCT v2.concept_id) additional_targets
 FROM answer_paths ap
 LEFT JOIN __voc__.concept_relationship h ON h.concept_id_2=ap.source_id AND h.relationship_id='Has Answer' AND h.invalid_reason IS NULL
 LEFT JOIN __voc__.concept q ON q.concept_id=h.concept_id_1 AND q.invalid_reason IS NULL
 LEFT JOIN __voc__.concept_relationship m ON m.concept_id_1=ap.source_id AND m.relationship_id='Maps to'
      AND m.invalid_reason IS NULL AND m.concept_id_2<>ap.target_id
 LEFT JOIN __voc__.concept v2 ON v2.concept_id=m.concept_id_2 AND v2.invalid_reason IS NULL
 GROUP BY 1,2,3,4,5,6
)
SELECT *,count(*) OVER (PARTITION BY source_vocabulary,loinc_code) AS ids_in_vocabulary,
 CASE WHEN additional_targets>0 THEN 'review_complex_map' WHEN source_id=target_id THEN 'standard_self_map'
      WHEN question_count>1 THEN 'shared_answer' ELSE 'check_source_contract' END AS review
FROM reuse ORDER BY loinc_code,source_vocabulary,source_code;
