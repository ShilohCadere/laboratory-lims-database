-- Assertions use explicit exceptions so they also run with plpgsql.check_asserts off.
BEGIN;
SET LOCAL search_path = lims, pg_catalog;
SET LOCAL TIME ZONE 'UTC';
CREATE FUNCTION pg_temp.verify(ok boolean, label text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'Failed: %',label; END IF;
    RAISE NOTICE 'PASS %',label;
END $$;

CREATE FUNCTION pg_temp.reject(stmt text, expected text, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE stmt;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE <> expected THEN RAISE; END IF;
        RAISE NOTICE 'PASS %',label;
        RETURN;
    END;
    RAISE EXCEPTION 'Expected rejection: %',label;
END $$;

SELECT pg_temp.verify((SELECT count(*)=2 AND count(DISTINCT location_id)=2
    FROM container_lookup WHERE sample_id='S001'),'split storage');
SELECT pg_temp.verify((SELECT location_id='L004' AND custodian_id='E2'
    FROM container_lookup WHERE container_id='C001'),'late scan and handoff');
SELECT pg_temp.verify((SELECT count(*)=2 FROM exceptions)
    AND EXISTS (SELECT FROM exceptions WHERE sample_id='S002' AND issue='missing customer ID')
    AND EXISTS (SELECT FROM exceptions WHERE sample_id='S005' AND issue='no container'),'exceptions');
SELECT pg_temp.verify((SELECT array_agg(project_id ORDER BY days_left)=ARRAY['P1','P2','P3']
    FROM deadline_watch('2025-12-15')),'inclusive deadline window');
SELECT pg_temp.verify((SELECT hours_down=4 FROM downtime WHERE instrument_id='I1'),'overlap');
SELECT pg_temp.verify((SELECT avg_hours=5 AND completed_samples=2 FROM turnaround
    WHERE sample_type='Groundwater'),'one duration per completed sample');
SELECT pg_temp.verify((SELECT waiting=1 AND repeated_requests=1 AND extra_attempts=1
    AND avg_wait_hours=2 FROM analysis_summary WHERE analysis_type='A'),'attempt counts');

SET CONSTRAINTS ALL IMMEDIATE;
SELECT pg_temp.reject($q$INSERT INTO container VALUES ('X','S001')$q$,'23514','initial movement');
SET CONSTRAINTS ALL DEFERRED;
SELECT pg_temp.reject($q$INSERT INTO container VALUES ('X','S001'),('Y','unknown')$q$,'23503','missing sample');
SELECT pg_temp.verify(NOT EXISTS (SELECT FROM container WHERE container_id='X'),'atomic insert');
SELECT pg_temp.reject($q$DELETE FROM sample WHERE sample_id='S001'$q$,'23503','occupied sample');
SELECT pg_temp.reject($q$DELETE FROM location WHERE location_id='L002'$q$,'23503','historical location');
SELECT pg_temp.reject($q$DELETE FROM container_movement$q$,'23514','immutable movement');
SELECT pg_temp.reject($q$UPDATE container_custody SET custodian_id=NULL$q$,'23514','immutable custody');
SELECT pg_temp.reject($q$INSERT INTO container VALUES ('C001','S002')$q$,'23505','duplicate barcode');
SELECT pg_temp.reject($q$INSERT INTO container VALUES (NULL,'S001')$q$,'23502','null barcode');

DO $$
DECLARE
    prefix text := 'INSERT INTO container_movement(container_id,location_id,employee_id,moved_at,reason,late_entry_reason) VALUES ';
BEGIN
    PERFORM pg_temp.reject(prefix || $q$('C001','L001','E2','2025-12-11 07:00','test','import')$q$,'23514','before receipt');
    PERFORM pg_temp.reject(prefix || $q$('C001','L001','E2',now()+interval '1 day','test',NULL)$q$,'23514','future time');
    PERFORM pg_temp.reject(prefix || $q$('C001','L001','E2','2025-12-11 12:00','test',NULL)$q$,'23514','missing explanation');
    PERFORM pg_temp.reject(prefix || $q$('C001','missing','E2','2025-12-11 12:00','test','import')$q$,'23503','unknown location');
    PERFORM pg_temp.reject(prefix || $q$('C001',NULL,'E2','2025-12-11 12:00','test','import')$q$,'23502','null location');
END $$;

INSERT INTO container_custody(container_id,actor_id,custodian_id,changed_at)
VALUES ('C001','E2',NULL,'2025-12-11 12:00');
SELECT pg_temp.verify((SELECT custodian_id IS NULL AND location_id='L004'
    FROM container_lookup WHERE container_id='C001'),'release without relocation');

INSERT INTO container_movement(container_id,location_id,employee_id,moved_at,reason,late_entry_reason)
VALUES ('C001','L003','E2','2025-12-11 11:00','Transfer','Test conflict');
SELECT pg_temp.verify((SELECT needs_review FROM container_lookup WHERE container_id='C001'),'conflict');
INSERT INTO container_movement(container_id,location_id,employee_id,moved_at,reason,late_entry_reason,corrects_id)
SELECT 'C001','L002','E2','2025-12-11 10:00','Wrong timestamp','Correction',movement_id
FROM container_movement WHERE reason='Transfer' AND location_id='L003';
SELECT pg_temp.verify((SELECT NOT needs_review AND location_id='L004' FROM container_lookup WHERE container_id='C001')
    AND (SELECT count(*)=5 FROM container_movement WHERE container_id='C001'),'amendment retains original');
ROLLBACK;
