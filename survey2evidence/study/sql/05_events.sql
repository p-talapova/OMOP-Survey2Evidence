-- Count actual responses, administrations and people separately.
CREATE TABLE __out__.sq_items AS
SELECT e.profile,a.form_version,a.respondent,a.status,a.gate,e.q_vocab,e.q_code,
 e.a_vocab,e.a_code,e.unit_vocab,e.unit_code,e.event_domain,e.quality,
 count(*) AS records,count(DISTINCT e.admin_id) AS forms,count(DISTINCT e.person_id) AS persons,
 count(e.num) AS numeric_records
FROM __out__.sq_evidence e JOIN __out__.sq_admin a USING(admin_id)
GROUP BY 1,2,3,4,5,6,7,8,9,10,11,12,13;

-- Candidate study facts. A report date is not an asthma onset or CGM start.
-- Keep explicit negatives in the assertion table. No writes to the clinical CDM.
CREATE TABLE __out__.sq_reported_fact AS
SELECT DISTINCT b.person_id,b.profile,b.index_date AS evidence_date,
 CASE b.profile WHEN 'asthma' THEN 'Condition' ELSE 'Observation' END AS fact_domain,
 CASE b.profile WHEN 'asthma' THEN 'SNOMED' ELSE 'T1DX' END AS fact_vocab,
 CASE b.profile WHEN 'asthma' THEN '195967001' ELSE 'cgm_binary' END AS fact_code,
 CASE b.profile WHEN 'asthma' THEN 'self_report_current' ELSE 'cgm_status_yes' END AS evidence_type
FROM __out__.sq_binary b WHERE b.result='yes';
CREATE TABLE __out__.sq_trace AS
SELECT f.*,s.admin_id,s.event_domain,s.event_id,s.rule_id,s.locus,s.repeat_no,
       x.link_level,x.related_domain,x.related_id
FROM __out__.sq_reported_fact f JOIN __out__.sq_assertion s USING(profile,person_id)
LEFT JOIN __in__.associated_event x ON x.admin_id=s.admin_id AND x.event_domain=s.event_domain AND x.event_id=s.event_id
WHERE s.gate='eligible' AND s.interpretation='yes';

-- Only the asthma profile uses external medical records. Default is an empty
-- set of approved event types. Site must opt in after provenance review.
CREATE TABLE __out__.sq_concordance (
 person_id bigint PRIMARY KEY,index_date date,report text,recorded boolean,
 independent_records bigint, last_recorded date
);
CREATE TABLE __out__.sq_event_flow (category text, persons bigint, records bigint);
__clinical__
CREATE TABLE __out__.sq_agreement AS
SELECT report,recorded,count(*) persons FROM __out__.sq_concordance GROUP BY 1,2;

INSERT INTO __out__.sq_candidates
SELECT code,person_id,index_date,index_date FROM __out__.sq_concordance c
CROSS JOIN LATERAL (VALUES (103,c.recorded),(104,c.recorded AND c.report='yes'),
 (105,c.recorded OR c.report='yes'),(106,c.recorded AND c.report='no'),(107,c.report='yes'),
 (108,true)) AS k(code,include_row) WHERE include_row;
-- Binary partial identification without missing-data assumptions.
INSERT INTO __out__.sq_metrics
SELECT profile,'yes_lower_bound',count(*) FILTER(WHERE result='yes'),count(*),
 round((count(*) FILTER(WHERE result='yes'))::numeric/count(*),4) FROM __out__.sq_binary GROUP BY 1
UNION ALL SELECT profile,'yes_upper_bound',count(*) FILTER(WHERE result<>'no'),count(*),
 round((count(*) FILTER(WHERE result<>'no'))::numeric/count(*),4) FROM __out__.sq_binary GROUP BY 1;
