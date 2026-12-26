-- Optional item-delivery log. One planned slot per administration and repeat,
-- even when no clinical event was created. Missing log rows are not "not asked".
CREATE TABLE __out__.sq_opportunity AS
SELECT o.admin_id,o.item_concept_id,o.repeat_no,o.disposition,
 a.profile,a.person_id,a.form_version,a.assessed,a.index_date,a.gate,a.status,
 c.vocabulary_id,c.concept_code,coalesce(ev.n,0) responses,
 CASE WHEN c.concept_id IS NULL THEN 'unknown_question'
      WHEN o.disposition='answered' AND coalesce(ev.usable,0)=0 THEN 'answer_unverified'
      WHEN o.disposition IN ('branch_skip','not_sent') AND coalesce(ev.n,0)>0 THEN 'route_conflict'
      ELSE o.disposition END AS state
FROM __in__.item_opportunity o JOIN __out__.sq_admin a USING(admin_id)
LEFT JOIN __voc__.concept c ON c.concept_id=o.item_concept_id
LEFT JOIN LATERAL (
 SELECT count(*) n, count(*) FILTER(WHERE e.quality='ok' AND
   (coalesce(e.answer_id,0)<>0 OR e.num IS NOT NULL)) usable
 FROM __out__.sq_evidence e WHERE e.admin_id=o.admin_id AND e.item_id=o.item_concept_id AND e.repeat_no=o.repeat_no
) ev ON true;
CREATE TABLE __out__.sq_completion AS
SELECT profile,form_version,vocabulary_id,concept_code,state,count(*) AS slots,
 count(DISTINCT admin_id) forms,count(DISTINCT person_id) persons
FROM __out__.sq_opportunity WHERE profile='items' AND assessed=index_date
AND gate IN ('eligible','partial','declined','skipped','invited')
GROUP BY 1,2,3,4,5;
INSERT INTO __out__.sq_candidates
SELECT DISTINCT 401,person_id,assessed,assessed FROM __out__.sq_opportunity
WHERE profile='items' AND gate IN ('eligible','partial') AND assessed=index_date AND state='answered'
UNION ALL
SELECT DISTINCT 402,person_id,assessed,assessed FROM __out__.sq_admin
WHERE profile='items' AND gate='eligible' AND assessed=index_date;
INSERT INTO __out__.sq_counts SELECT d.cohort_id,count(c.subject_id),count(DISTINCT c.subject_id)
FROM unnest(ARRAY[__ids__]) AS d(cohort_id) LEFT JOIN __out__.sq_candidates c ON c.cohort_definition_id=d.cohort_id GROUP BY 1;
