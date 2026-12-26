-- Deliberately tiny CDM projection. LOCAL and T1DX numeric IDs are fixtures.
CREATE TABLE __cdm__.observation_period(person_id bigint,observation_period_start_date date,observation_period_end_date date);
INSERT INTO __cdm__.observation_period SELECT i,date '2025-01-01',CASE WHEN i=9 THEN date '2026-10-01' ELSE date '2027-01-01' END FROM generate_series(1,12) i;
CREATE TABLE __voc__.concept(concept_id int PRIMARY KEY,vocabulary_id text,concept_code text,domain_id text,standard_concept text DEFAULT 'S',invalid_reason text);
INSERT INTO __voc__.concept(concept_id,vocabulary_id,concept_code,domain_id) VALUES
(45877994,'LOINC','LA33-6','Meas Value'),(45878245,'LOINC','LA32-8','Meas Value'),
(45877986,'LOINC','LA4489-6','Meas Value'),(8554,'UCUM','%','Unit'),
(317009,'SNOMED','195967001','Condition'),(3042932,'LOINC','44261-6','Observation'),
(2100000001,'LOCAL','current_diseases','Observation'),(2100000002,'LOCAL','current_asthma','Observation'),
(2100000003,'LOCAL','ever_asthma','Observation'),(2100000004,'LOCAL','daughter_history','Observation'),
(2100000005,'LOCAL','doctor_ever_told','Observation'),(2100000006,'LOCAL','reported_current_asthma','Observation'),
(2100000101,'T1DX','cgm_binary','Observation'),(2100000102,'T1DX','connected_pen_binary','Observation'),
(2100000103,'T1DX','cgm_use_perc','Measurement');
INSERT INTO __voc__.concept(concept_id,vocabulary_id,concept_code,domain_id,standard_concept) VALUES
 (2100000111,'T1DX','T1DX0185','Meas Value',NULL),(2100000112,'T1DX','T1DX0110','Meas Value',NULL),
 (2100000113,'T1DX','T1DX0179','Meas Value',NULL);
CREATE TABLE __voc__.concept_relationship(concept_id_1 int,concept_id_2 int,relationship_id text,invalid_reason text);
INSERT INTO __voc__.concept_relationship
SELECT q,a,'Has Answer',NULL FROM generate_series(2100000101,2100000102) q CROSS JOIN generate_series(2100000111,2100000113) a;
INSERT INTO __voc__.concept_relationship VALUES (2100000111,45877994,'Maps to',NULL),
 (2100000112,45878245,'Maps to',NULL),(2100000113,45877986,'Maps to',NULL);
CREATE TABLE __cdm__.observation(observation_id bigint PRIMARY KEY,person_id bigint,observation_date date,
 observation_concept_id int,value_as_concept_id int,value_as_number numeric,unit_concept_id int);
CREATE TABLE __cdm__.measurement(measurement_id bigint PRIMARY KEY,person_id bigint,measurement_date date,
 measurement_concept_id int,value_as_concept_id int,value_as_number numeric,unit_concept_id int);

INSERT INTO __in__.target SELECT profile,i,date '2026-08-01'
 FROM (VALUES('asthma'),('t1dx'),('phq9')) p(profile) CROSS JOIN generate_series(1,13) i;
-- Person 13 has no observation period. For each profile 12 people are eligible.
INSERT INTO __in__.administration
SELECT 100+i,'asthma',i,CASE WHEN i=10 THEN 'ASTHMA-v2' ELSE 'ASTHMA-v1' END,
 CASE WHEN i=9 THEN 'proxy' ELSE 'self' END,CASE WHEN i=11 THEN 'skipped' ELSE 'complete' END,
 date '2026-08-01',date '2026-08-01' FROM generate_series(1,11) i;
INSERT INTO __in__.administration
SELECT 200+i,'t1dx',i,'T1DX-v1','registry',
 CASE i WHEN 9 THEN 'partial' WHEN 10 THEN 'declined' WHEN 11 THEN 'invited' ELSE 'complete' END,
 date '2026-08-01',date '2026-08-01' FROM generate_series(1,11) i;
INSERT INTO __in__.administration VALUES (220,'t1dx',4,'T1DX-v1','registry','complete','2026-08-01','2026-08-01');
-- Current disease list, direct yes/no, history, daughter, clinician-told, precoordinated, conflict, proxy, changed version.
INSERT INTO __cdm__.observation
SELECT e,p,date '2026-08-01',2100000000+q,a,NULL,NULL FROM (VALUES
 (1,1,1,317009),(2,2,2,45877994),(3,3,2,45878245),(4,4,3,45877994),(5,5,4,317009),
 (6,6,5,317009),(7,7,6,NULL),(8,8,2,45877994),(9,8,2,45878245),(10,9,2,45877994),
 (11,10,2,45877994),(12,1,2,45877994)
) v(e,p,q,a);
INSERT INTO __in__.link SELECT 100+person_id,'Observation',observation_id,NULL,1 FROM __cdm__.observation;
-- Distinct levels of provenance. The linked fact is not independent corroboration.
INSERT INTO __in__.associated_event VALUES
 (101,'Observation',1,'answer','Condition',801),
 (102,'Observation',2,'question','Condition',802),
 (107,'Observation',7,'assertion','Condition',803);
INSERT INTO __cdm__.observation
SELECT e,p,date '2026-08-01',2100000100+q,a,NULL,NULL FROM (VALUES
 (21,1,1,45877994),(22,2,1,45878245),(23,2,2,45877994),(24,3,1,45877986),
 (25,4,1,45877994),(26,5,1,45877994),(27,5,1,45878245),(28,6,2,45877994),
 (29,7,1,45877994),(30,8,1,45877994),(31,9,1,45877994)
) v(e,p,q,a);
INSERT INTO __in__.link
SELECT 200+person_id,'Observation',observation_id,
 CASE WHEN observation_id=30 THEN 'T1DX0110' WHEN value_as_concept_id=45877994 THEN 'T1DX0185'
 WHEN value_as_concept_id=45878245 THEN 'T1DX0110' ELSE 'T1DX0179' END,1
FROM __cdm__.observation WHERE observation_id>=21;
-- Two event tables deliberately share PK 21. Person 4's percentage is on a different form.
INSERT INTO __cdm__.measurement
SELECT e,p,date '2026-08-01',2100000103,NULL,v,8554 FROM (VALUES (21,1,85),(22,4,90),(23,7,105)) x(e,p,v);
INSERT INTO __in__.link VALUES (201,'Measurement',21,NULL,1),(220,'Measurement',22,NULL,1),(207,'Measurement',23,NULL,1);
-- Each row is a captured total. Two representations of the same total on form 301.
CREATE TEMP TABLE totals(e int,ad int,p int,day int,value numeric,kind text,delay int);
INSERT INTO totals VALUES
 (101,301,1,-7,14,'O',0),(101,301,1,-7,14,'M',0),(102,302,1,85,10,'O',0),(103,303,1,95,6,'O',0),
 (104,304,2,-30,5,'M',0),(105,305,2,60,8,'M',0),
 (106,306,3,-1,12,'O',0),(107,307,3,90,29,'O',0),
 (108,308,4,-5,9,'O',0),(109,309,4,90,8,'O',0),(110,310,4,90,3,'O',0),
 (111,311,5,-2,20,'O',5),(112,312,5,90,7,'O',0),
 (113,313,6,-31,9,'O',0),(114,314,6,121,7,'O',0),
 (115,315,7,-4,5,'O',0),(116,315,7,-4,6,'O',0),
 (117,317,8,-10,12,'O',0),(118,318,8,-1,10,'O',0),(119,319,8,120,0,'O',0),
 (120,320,9,-1,8,'O',0),(121,321,9,90,5,'O',0),(122,322,10,0,13,'O',0),
 (123,323,11,-4,7.5,'O',0);
INSERT INTO __in__.administration
SELECT DISTINCT ad,'phq9',p,'PHQ9','self','complete',date '2026-08-01'+day,date '2026-08-01'+day+delay FROM totals;
INSERT INTO __cdm__.observation SELECT e,p,date '2026-08-01'+day,3042932,NULL,value,NULL FROM totals WHERE kind='O';
INSERT INTO __cdm__.measurement SELECT e,p,date '2026-08-01'+day,3042932,NULL,value,NULL FROM totals WHERE kind='M';
INSERT INTO __in__.link SELECT ad,CASE WHEN kind='O' THEN 'Observation' ELSE 'Measurement' END,e,NULL,1 FROM totals;
