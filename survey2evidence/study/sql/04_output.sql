CREATE TABLE __out__.sq_candidates AS
SELECT CASE profile WHEN 'asthma' THEN 100 WHEN 't1dx' THEN 200 WHEN 'items' THEN 400 ELSE 300 END AS cohort_definition_id,
 person_id AS subject_id,index_date AS cohort_start_date,index_date AS cohort_end_date
FROM __out__.sq_target WHERE period_count=1
UNION ALL
SELECT (CASE WHEN profile='asthma' THEN 100 ELSE 200 END)+(CASE result WHEN 'yes' THEN 1 ELSE 2 END),
 person_id,index_date,index_date FROM __out__.sq_binary WHERE result IN ('yes','no')
UNION ALL SELECT 301,person_id,assessed,assessed FROM __out__.sq_day WHERE score IS NOT NULL
UNION ALL SELECT 302,person_id,assessed,assessed FROM __out__.sq_day WHERE score>=__threshold__;
ALTER TABLE __out__.sq_candidates ADD PRIMARY KEY(cohort_definition_id,subject_id,cohort_start_date);
CREATE TABLE __out__.sq_metrics AS
WITH binary_results AS (
 SELECT profile,count(*) eligible,count(*) FILTER(WHERE result='yes') positives,
 count(*) FILTER(WHERE result IN ('yes','no')) answers
 FROM __out__.sq_binary GROUP BY 1
), measures AS (
 SELECT profile,'positive_among_known' AS metric,positives AS n,answers AS denominator,
        positives::numeric/nullif(answers,0) AS estimate FROM binary_results
 UNION ALL SELECT profile,'known_coverage',answers,eligible,answers::numeric/eligible FROM binary_results
 UNION ALL SELECT 't1dx','mean_cgm_use_percent_14d',count(percent_14d),count(*),avg(percent_14d) FROM __out__.sq_cgm
 UNION ALL SELECT 'phq9','baseline_coverage',count(baseline_score),count(*),count(baseline_score)::numeric/nullif(count(*),0) FROM __out__.sq_pair
 UNION ALL SELECT 'phq9','followup_coverage',count(follow_score),count(*),count(follow_score)::numeric/nullif(count(*),0) FROM __out__.sq_pair
 UNION ALL SELECT 'phq9','paired_coverage',count(change),count(*),count(change)::numeric/nullif(count(*),0) FROM __out__.sq_pair
 UNION ALL SELECT 'phq9','mean_change_paired',count(change),count(*),avg(change) FROM __out__.sq_pair
 UNION ALL SELECT 'phq9','mean_change_full_window',count(change),count(*),avg(change) FROM __out__.sq_pair WHERE full_window
 UNION ALL SELECT 'phq9','followup_threshold_among_scored',count(*) FILTER(WHERE follow_score>=__threshold__),count(follow_score),
       (count(*) FILTER(WHERE follow_score>=__threshold__))::numeric/nullif(count(follow_score),0) FROM __out__.sq_pair
) SELECT profile,metric,n,denominator,round(estimate::numeric,4) AS estimate FROM measures WHERE profile IN (__profiles__);

CREATE TABLE __out__.sq_audit AS
SELECT profile,'eligibility' AS stage,CASE WHEN period_count=1 THEN 'eligible' ELSE 'no_unique_period' END AS category,count(*) AS n
FROM __out__.sq_target GROUP BY 1,3
UNION ALL SELECT profile,'administrations',gate,count(*) FROM __out__.sq_admin GROUP BY 1,3
UNION ALL SELECT profile,'evidence',quality,count(*) FROM __out__.sq_evidence GROUP BY 1,3
UNION ALL SELECT profile,'cross_domain','review',count(*) FROM __out__.sq_evidence WHERE expected_domain<>event_domain GROUP BY 1
UNION ALL SELECT profile,'assertions',interpretation,count(*) FROM __out__.sq_assertion GROUP BY 1,3
UNION ALL SELECT profile,'person_status',result,count(*) FROM __out__.sq_binary GROUP BY 1,3
UNION ALL SELECT 't1dx','percent_14d',status,count(*) FROM __out__.sq_cgm GROUP BY 3
UNION ALL SELECT 'phq9','forms_scored',status,count(*) FROM __out__.sq_scores GROUP BY 3
UNION ALL SELECT 'phq9','days_scored',CASE WHEN score IS NULL THEN 'excluded' ELSE 'usable' END,count(*) FROM __out__.sq_day GROUP BY 3
UNION ALL SELECT 'phq9','paired','window_incomplete',count(*) FROM __out__.sq_pair WHERE NOT full_window HAVING count(*)>0;
CREATE TABLE __out__.sq_counts(cohort_id integer PRIMARY KEY,entries bigint,persons bigint);
