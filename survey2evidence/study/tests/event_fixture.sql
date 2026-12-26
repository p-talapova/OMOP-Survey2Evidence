-- The type IDs below belong ONLY to this fixture.
CREATE TABLE __cdm__.condition_occurrence(condition_occurrence_id bigint PRIMARY KEY,person_id bigint,
 condition_start_date date,condition_concept_id integer,condition_type_concept_id integer);
INSERT INTO __in__.approved_condition_type VALUES (2000000222,true),(2000000333,false);
INSERT INTO __cdm__.condition_occurrence
SELECT e,p,date '2026-08-01'+d,317009,typ FROM (VALUES
(801,1,0,2000000333),(802,2,-3,2000000222),(803,7,0,2000000333),
(804,1,-365,2000000222),(805,1,-1,2000000222),(806,2,-80,2000000333),
(807,3,-7,2000000222),(808,4,-366,2000000222),(809,5,0,2000000222),
(810,12,-90,2000000222)) v(e,p,d,typ);
