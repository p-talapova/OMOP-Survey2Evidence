-- Interface to be populated by the site, not an OMOP extension.
-- Replace __in__ with a fresh input schema if using manually.
CREATE TABLE __in__.target (
 profile text NOT NULL CHECK (profile IN ('asthma','phq9','t1dx','items')),
 person_id bigint NOT NULL, index_date date NOT NULL, PRIMARY KEY(profile,person_id)
);
CREATE TABLE __in__.administration (
 admin_id bigint PRIMARY KEY, profile text NOT NULL, person_id bigint NOT NULL,
 form_version text NOT NULL, respondent text NOT NULL,
 status text NOT NULL CHECK (status IN ('complete','partial','invited','declined','skipped')),
 assessed date NOT NULL, available date NOT NULL CHECK(available >= assessed)
);
CREATE TABLE __in__.link (
 admin_id bigint NOT NULL REFERENCES __in__.administration,
 event_domain text NOT NULL CHECK(event_domain IN ('Observation','Measurement')),
 event_id bigint NOT NULL,
 source_answer_code text, repeat_no integer NOT NULL DEFAULT 1 CHECK(repeat_no>0),
 PRIMARY KEY(event_domain,event_id)
);
-- Optional associated events remain at their true semantic level.
CREATE TABLE __in__.associated_event (
 admin_id bigint NOT NULL REFERENCES __in__.administration,
 event_domain text NOT NULL, event_id bigint NOT NULL,
 link_level text NOT NULL CHECK(link_level IN ('question','answer','assertion')),
 related_domain text NOT NULL, related_id bigint NOT NULL,
 PRIMARY KEY(admin_id,event_domain,event_id,link_level,related_domain,related_id)
);

CREATE TABLE __in__.approved_condition_type (
 condition_type_concept_id integer PRIMARY KEY, independent boolean NOT NULL
);

CREATE TABLE __in__.item_opportunity (
 admin_id bigint NOT NULL REFERENCES __in__.administration, item_concept_id integer NOT NULL,
 repeat_no integer NOT NULL CHECK(repeat_no>0),
 disposition text NOT NULL CHECK(disposition IN ('answered','unknown','unanswered','refused','branch_skip','not_sent','undetermined')),
 PRIMARY KEY(admin_id,item_concept_id,repeat_no)
);
