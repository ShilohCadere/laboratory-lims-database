BEGIN;
SET LOCAL search_path = lims, pg_catalog;

CREATE VIEW valid_movement AS
SELECT m.* FROM container_movement m
WHERE NOT EXISTS (SELECT FROM container_movement amendment
                  WHERE amendment.corrects_id = m.movement_id);

CREATE VIEW current_container_location AS
SELECT DISTINCT ON (container_id) container_id, location_id, moved_at, movement_id,
       count(*) OVER (PARTITION BY container_id, moved_at) > 1 AS needs_review
FROM valid_movement
ORDER BY container_id, moved_at DESC, movement_id DESC;

CREATE VIEW current_container_custody AS
SELECT DISTINCT ON (container_id) container_id, custodian_id, changed_at
FROM container_custody ORDER BY container_id, changed_at DESC, custody_id DESC;

CREATE VIEW container_lookup AS
SELECT c.sample_id, c.container_id, l.location_id, l.location_name, l.department,
       m.moved_at, m.needs_review, h.custodian_id,
       e.first_name || ' ' || e.last_name AS custodian
FROM container c
JOIN current_container_location m USING (container_id)
JOIN location l USING (location_id)
LEFT JOIN current_container_custody h USING (container_id)
LEFT JOIN employee e ON e.employee_id = h.custodian_id;

CREATE VIEW exceptions AS
SELECT sample_id, 'missing customer ID' AS issue, sample_id::text AS record_id
FROM sample WHERE nullif(btrim(customer_sample_id),'') IS NULL
UNION ALL
SELECT sample_id, 'no container', sample_id FROM sample s
WHERE NOT EXISTS (SELECT FROM container c WHERE c.sample_id=s.sample_id)
UNION ALL
SELECT DISTINCT c.sample_id, 'movement time conflict', c.container_id
FROM container c JOIN valid_movement m USING (container_id)
GROUP BY c.sample_id,c.container_id,m.moved_at HAVING count(*) > 1
UNION ALL
SELECT s.sample_id, 'analysis chronology', r.request_id
FROM sample s JOIN analysis_request r USING (sample_id)
WHERE r.requested_at < s.received_at OR EXISTS
    (SELECT FROM analysis_attempt a WHERE a.request_id=r.request_id AND a.started_at < r.requested_at);

CREATE FUNCTION deadline_watch(as_of date)
RETURNS TABLE(project_id text, due_date date, days_left integer, flag text)
LANGUAGE sql STABLE AS $$
    SELECT p.project_id,p.due_date,p.due_date-as_of,
           CASE WHEN p.due_date < as_of THEN 'overdue' ELSE 'due soon' END
    FROM lims.project p WHERE p.delivered_at IS NULL AND p.due_date <= as_of + 3
$$;

CREATE VIEW analysis_summary AS
WITH requests AS (
    SELECT r.request_id,r.analysis_type,r.requested_at,
           min(a.started_at) AS first_start, count(a.attempt_no) AS attempts
    FROM analysis_request r LEFT JOIN analysis_attempt a USING (request_id)
    GROUP BY r.request_id
)
SELECT analysis_type,count(*) AS requests,
       count(*) FILTER (WHERE first_start IS NULL) AS waiting,
       round(avg(extract(epoch FROM first_start-requested_at)/3600)
             FILTER (WHERE first_start >= requested_at),2) AS avg_wait_hours,
       count(*) FILTER (WHERE attempts > 1) AS repeated_requests,
       sum(greatest(attempts-1,0)) AS extra_attempts
FROM requests GROUP BY analysis_type;

CREATE VIEW turnaround AS
WITH results AS (
    SELECT s.sample_id,s.sample_type,s.received_at,r.request_id,
           min(a.finished_at) FILTER (WHERE a.outcome='pass') AS passed_at
    FROM sample s JOIN analysis_request r USING (sample_id)
    LEFT JOIN analysis_attempt a USING (request_id)
    GROUP BY s.sample_id,r.request_id
), completed AS (
    SELECT sample_id,sample_type,max(passed_at)-received_at AS duration
    FROM results GROUP BY sample_id,sample_type,received_at
    HAVING count(*)=count(passed_at) AND min(passed_at)>=received_at
)
SELECT sample_type,count(*) AS completed_samples,
       round(avg(extract(epoch FROM duration)/3600),2) AS avg_hours
FROM completed GROUP BY sample_type;

-- Merge intersecting downtime intervals before summing them.
CREATE VIEW downtime AS
WITH merged AS (
    SELECT instrument_id, unnest(range_agg(tstzrange(started_at,ended_at,'[)'))) AS span
    FROM instrument_downtime GROUP BY instrument_id
)
SELECT i.instrument_id,coalesce(round(sum(extract(epoch FROM upper(span)-lower(span)) / 3600),2),0) AS hours_down
FROM instrument i LEFT JOIN merged USING (instrument_id) GROUP BY i.instrument_id;
COMMIT;
