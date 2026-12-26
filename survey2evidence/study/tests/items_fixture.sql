INSERT INTO __in__.target SELECT 'items',person_id,index_date FROM __in__.target WHERE profile='t1dx';
INSERT INTO __in__.administration
SELECT 400+i,'items',i,'FORM-A-1','self',CASE i WHEN 2 THEN 'partial' WHEN 6 THEN 'invited' ELSE 'complete' END,
 date '2026-08-01',date '2026-08-01' FROM generate_series(1,7) i;
INSERT INTO __voc__.concept(concept_id,vocabulary_id,concept_code,domain_id) VALUES (2100000201,'LOCAL','other_disease','Meas Value');
INSERT INTO __cdm__.observation VALUES
(501,1,'2026-08-01',2100000001,317009,NULL,NULL),(502,1,'2026-08-01',2100000001,2100000201,NULL,NULL),
(503,2,'2026-08-01',2100000002,45878245,NULL,NULL),(504,7,'2026-08-01',2100000002,45877994,NULL,NULL);
INSERT INTO __in__.link SELECT 400+person_id,'Observation',observation_id,NULL,1 FROM __cdm__.observation WHERE observation_id>=501;
INSERT INTO __in__.item_opportunity VALUES
(401,2100000001,1,'answered'),(402,2100000002,1,'answered'),(403,2100000002,1,'branch_skip'),
(404,2100000002,1,'refused'),(405,2100000002,1,'answered'),(406,2100000002,1,'not_sent'),
(407,2100000002,1,'branch_skip'),(402,2100000002,2,'unanswered');
