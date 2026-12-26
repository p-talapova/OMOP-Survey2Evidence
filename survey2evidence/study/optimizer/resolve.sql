-- Synthetic SQLite study tables. No writes to an OMOP vocabulary or clinical domain.
-- Calculate the latest *opportunity* first. A skipped question at the latest
-- assessment cannot silently turn into an affirmative answer from an older one.
WITH eligible AS (
    SELECT a.person_id, a.site, a.version, a.admin_id, a.assessed,
           i.item, o.question, o.disposition, a.respondent,
           MAX(a.assessed) OVER (PARTITION BY a.person_id, i.item) AS latest
    FROM administration a
    JOIN opportunity o USING (admin_id)
    JOIN instrument i ON i.version=a.version AND i.question=o.question
    WHERE a.assessed < :index_day AND a.available < :index_day
        AND (:version IS NULL OR a.version = :version)
),
evidence AS (
    SELECT e.*, obs.observation_id,
           -- Missing respondent or disposition cannot authorize a signed self-report.
           CASE WHEN e.respondent IS NOT 'self' OR e.disposition IS NULL
                     OR e.disposition NOT IN ('answered', 'branch_skip', 'unanswered') THEN 'unmapped'
                WHEN e.disposition <> 'answered' AND obs.observation_id IS NOT NULL THEN 'conflict'
                WHEN e.disposition = 'branch_skip' THEN 'skip'
                WHEN e.disposition = 'unanswered' THEN 'missing'
                WHEN obs.observation_id IS NULL THEN 'missing'
                ELSE COALESCE(r.meaning, 'unmapped') END AS meaning
    FROM eligible e
    LEFT JOIN observation obs ON obs.admin_id=e.admin_id
        AND obs.observation_source_value=e.question AND obs.person_id=e.person_id
    LEFT JOIN answer_rule r ON r.site=e.site AND r.version=e.version
        AND r.question=e.question AND r.raw=obs.value_source_value
    WHERE e.assessed=e.latest
)
SELECT site, version, person_id, item, assessed,
       CASE WHEN MAX(meaning='unmapped')=1 THEN 'unmapped'
            WHEN COUNT(DISTINCT meaning)>1 THEN 'conflict'
            ELSE MIN(meaning) END AS state,
       GROUP_CONCAT(DISTINCT admin_id) AS admin_ids,
       GROUP_CONCAT(DISTINCT observation_id) AS evidence_ids
FROM evidence
GROUP BY site, version, person_id, item, assessed
ORDER BY person_id, item;
