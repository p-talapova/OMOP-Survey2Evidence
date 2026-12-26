-- Run AFTER creating the empty study input tables via contract.sql.
-- Example for a site with a verified local administration crosswalk.
-- Replace schema tokens and the target cohort ID before use.
-- Local columns are specified here so the site mapping is explicit.
BEGIN;
INSERT INTO __in__.target(profile,person_id,index_date)
SELECT 't1dx',subject_id,min(cohort_start_date)
FROM __site__.cohort WHERE cohort_definition_id=__target_id__ GROUP BY subject_id;

-- registry_admin must be built from the registry visit and form metadata.
-- The version normalization, subject and item ownership must be reviewed locally.
INSERT INTO __in__.administration(admin_id,profile,person_id,form_version,respondent,status,assessed,available)
SELECT a.admin_id,'t1dx',a.person_id,a.approved_version,a.respondent,a.form_status,a.visit_date,a.available_date
FROM __site__.registry_admin a JOIN __in__.target t
 ON t.person_id=a.person_id AND t.profile='t1dx' AND t.index_date=a.visit_date
WHERE a.instrument='T1DX';

INSERT INTO __in__.link(admin_id,event_domain,event_id,source_answer_code,repeat_no)
SELECT x.admin_id,x.event_domain,x.event_id,x.source_answer_code,x.repeat_no
FROM __site__.registry_item_event x JOIN __in__.administration a USING(admin_id)
WHERE a.profile='t1dx';
COMMIT;
