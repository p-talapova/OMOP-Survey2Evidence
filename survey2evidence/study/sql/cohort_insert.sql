INSERT INTO @cohort_database_schema.@cohort_table
(cohort_definition_id, subject_id, cohort_start_date, cohort_end_date)
SELECT cohort_definition_id, subject_id, cohort_start_date, cohort_end_date
FROM __out__.sq_candidates WHERE cohort_definition_id = __cohort_id__;
