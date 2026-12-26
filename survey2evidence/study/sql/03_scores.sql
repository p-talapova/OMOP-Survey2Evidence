-- Preserve the captured total. Reject ambiguous records within an administration.
CREATE TABLE __out__.sq_scores AS
WITH by_form AS (
 SELECT person_id,admin_id,assessed,available,count(*) n_records,min(num) raw_total,
 count(DISTINCT num) n_values,
 bool_and(quality='ok' AND num IS NOT NULL AND num BETWEEN 0 AND 27 AND num=trunc(num)) AS valid
 FROM __out__.sq_evidence WHERE profile='phq9' AND gate='eligible'
 AND q_vocab='LOINC' AND q_code='44261-6'
 GROUP BY 1,2,3,4
)
SELECT *, CASE WHEN NOT valid THEN 'invalid' WHEN n_values<>1 THEN 'conflict' ELSE 'valid' END status,
 CASE WHEN valid AND n_values=1 THEN raw_total END AS score
FROM by_form;
-- Collapse identical copies only after administration-level checks. Distinct valid
-- totals on the same date are unresolved. Never use post-index information at baseline.
CREATE TABLE __out__.sq_day AS
SELECT s.person_id,t.index_date,s.assessed,min(s.available) first_available,
       count(*) n_forms, min(s.score) FILTER(WHERE s.score IS NOT NULL) AS low_score,
       CASE WHEN count(DISTINCT s.score)=1 AND bool_and(s.status='valid') THEN min(s.score) END AS score
FROM __out__.sq_scores s JOIN __out__.sq_target t ON t.profile='phq9' AND t.person_id=s.person_id
WHERE (s.assessed>=t.index_date OR s.available<t.index_date)
GROUP BY 1,2,3;
CREATE INDEX ON __out__.sq_day(person_id,assessed);

CREATE TABLE __out__.sq_pair AS
SELECT t.person_id,t.index_date,
 t.start_date<=t.index_date+(__b0__) AND t.end_date>=t.index_date+(__f1__) AS full_window,
 b.assessed AS baseline_date,b.score AS baseline_score,
 f.assessed AS follow_date,f.score AS follow_score,f.score-b.score AS change
FROM __out__.sq_target t
LEFT JOIN LATERAL (
 SELECT * FROM __out__.sq_day d WHERE d.person_id=t.person_id AND d.score IS NOT NULL
 AND d.assessed BETWEEN t.index_date+(__b0__) AND t.index_date+(__b1__)
 ORDER BY d.assessed DESC LIMIT 1
) b ON true
LEFT JOIN LATERAL (
 SELECT * FROM __out__.sq_day d WHERE d.person_id=t.person_id AND d.score IS NOT NULL
 AND d.assessed BETWEEN t.index_date+(__f0__) AND t.index_date+(__f1__)
 ORDER BY abs((d.assessed-t.index_date)-(__ft__)),d.assessed LIMIT 1
) f ON true
WHERE t.profile='phq9' AND t.period_count=1;
CREATE UNIQUE INDEX ON __out__.sq_pair(person_id);
