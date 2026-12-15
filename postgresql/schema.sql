-- Install once in an empty namespace. Never replace an existing installation.
BEGIN;
CREATE SCHEMA lims;
SET LOCAL search_path = lims, pg_catalog;

CREATE TABLE employee (
    employee_id text PRIMARY KEY,
    first_name text NOT NULL,
    last_name text NOT NULL,
    job_role text NOT NULL,
    hired_on date NOT NULL
);

CREATE TABLE project (
    project_id text PRIMARY KEY,
    customer_name text NOT NULL,
    owner_id text NOT NULL REFERENCES employee,
    due_date date NOT NULL,
    status text NOT NULL CHECK (status IN ('not started','sample preparation',
        'sample analysis','data analysis','data review','complete')),
    delivered_at timestamptz,
    CHECK ((status = 'complete') = (delivered_at IS NOT NULL))
);

CREATE TABLE sample (
    sample_id varchar(20) PRIMARY KEY,
    project_id text NOT NULL REFERENCES project,
    customer_sample_id varchar(100),
    sample_type varchar(50) NOT NULL CHECK (btrim(sample_type) <> ''),
    received_at timestamptz NOT NULL,
    disposal_eligible_on date
);

CREATE TABLE location (
    location_id varchar(10) PRIMARY KEY CHECK (location_id ~ '^[A-Za-z0-9]+$'),
    location_name varchar(100) NOT NULL CHECK (btrim(location_name) <> ''),
    department varchar(50) NOT NULL CHECK (btrim(department) <> ''),
    location_type varchar(50) NOT NULL CHECK (btrim(location_type) <> '')
);

CREATE TABLE container (
    container_id varchar(25) PRIMARY KEY,
    sample_id varchar(20) NOT NULL REFERENCES sample ON DELETE RESTRICT
);

-- An amendment is a new event that supersedes one event of the same container.
CREATE TABLE container_movement (
    movement_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    container_id varchar(25) NOT NULL REFERENCES container ON DELETE RESTRICT,
    location_id varchar(10) NOT NULL REFERENCES location ON DELETE RESTRICT,
    employee_id text NOT NULL REFERENCES employee,
    moved_at timestamptz NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    reason text NOT NULL CHECK (btrim(reason) <> ''),
    late_entry_reason text CHECK (btrim(late_entry_reason) <> ''),
    corrects_id bigint UNIQUE,
    UNIQUE (container_id, movement_id),
    FOREIGN KEY (container_id, corrects_id)
        REFERENCES container_movement (container_id, movement_id),
    CHECK (corrects_id IS DISTINCT FROM movement_id),
    CHECK (moved_at <= recorded_at)
);
CREATE INDEX movement_recent ON container_movement
    (container_id, moved_at DESC, movement_id DESC);

-- A release is an event with no new custodian. The actor is always recorded.
CREATE TABLE container_custody (
    custody_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    container_id varchar(25) NOT NULL REFERENCES container,
    actor_id text NOT NULL REFERENCES employee,
    custodian_id text REFERENCES employee,
    changed_at timestamptz NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CHECK (changed_at <= recorded_at)
);
CREATE INDEX custody_recent ON container_custody
    (container_id, changed_at DESC, custody_id DESC);

CREATE FUNCTION stamp_event() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, lims AS $$
DECLARE
    event_time timestamptz;
    receipt timestamptz;
BEGIN
    NEW.recorded_at := clock_timestamp();
    IF TG_TABLE_NAME = 'container_movement' THEN
        event_time := NEW.moved_at;
        IF NEW.corrects_id IS NOT NULL AND NOT EXISTS (
            SELECT FROM container_movement
            WHERE container_id = NEW.container_id AND movement_id = NEW.corrects_id
        ) THEN
            RAISE EXCEPTION 'Correction must reference a prior movement of this container'
                USING ERRCODE = '23514';
        END IF;
        IF event_time < NEW.recorded_at - interval '1 minute'
            AND NEW.late_entry_reason IS NULL THEN
            RAISE EXCEPTION 'Document the late entry' USING ERRCODE = '23514';
        END IF;
    ELSE
        event_time := NEW.changed_at;
    END IF;
    SELECT s.received_at INTO receipt FROM container c JOIN sample s USING (sample_id)
        WHERE c.container_id = NEW.container_id;
    IF event_time < receipt THEN
        RAISE EXCEPTION 'Event precedes receipt' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION preserve_history() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Historical records cannot be overwritten' USING ERRCODE = '23514';
END $$;

CREATE TRIGGER stamp BEFORE INSERT ON container_movement
    FOR EACH ROW EXECUTE FUNCTION stamp_event();
CREATE TRIGGER stamp BEFORE INSERT ON container_custody
    FOR EACH ROW EXECUTE FUNCTION stamp_event();
CREATE TRIGGER preserve BEFORE UPDATE OR DELETE OR TRUNCATE ON container_movement
    FOR EACH STATEMENT EXECUTE FUNCTION preserve_history();
CREATE TRIGGER preserve BEFORE UPDATE OR DELETE OR TRUNCATE ON container_custody
    FOR EACH STATEMENT EXECUTE FUNCTION preserve_history();
CREATE TRIGGER preserve_parent BEFORE UPDATE OF sample_id ON container
    FOR EACH ROW WHEN (OLD.sample_id IS DISTINCT FROM NEW.sample_id)
    EXECUTE FUNCTION preserve_history();
CREATE TRIGGER preserve_receipt BEFORE UPDATE OF received_at ON sample
    FOR EACH ROW WHEN (OLD.received_at IS DISTINCT FROM NEW.received_at)
    EXECUTE FUNCTION preserve_history();

CREATE FUNCTION require_movement() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, lims AS $$
BEGIN
    IF EXISTS (SELECT FROM container WHERE container_id = NEW.container_id)
       AND NOT EXISTS (SELECT FROM container_movement WHERE container_id = NEW.container_id) THEN
        RAISE EXCEPTION 'A container requires an initial location' USING ERRCODE = '23514';
    END IF;
    RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER initial_location AFTER INSERT ON container
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION require_movement();

CREATE TABLE instrument (
    instrument_id text PRIMARY KEY,
    instrument_type text NOT NULL,
    status text NOT NULL CHECK (status IN ('ready','in use','out of service','repair service requested')),
    calibrated_on date NOT NULL,
    renewal_on date NOT NULL CHECK (renewal_on > calibrated_on)
);
CREATE TABLE instrument_downtime (
    instrument_id text REFERENCES instrument,
    started_at timestamptz,
    ended_at timestamptz NOT NULL CHECK (ended_at > started_at),
    PRIMARY KEY (instrument_id, started_at)
);

CREATE TABLE analysis_request (
    request_id text PRIMARY KEY,
    sample_id varchar(20) NOT NULL REFERENCES sample,
    analysis_type text NOT NULL,
    requested_at timestamptz NOT NULL
);
CREATE TABLE analysis_attempt (
    request_id text REFERENCES analysis_request,
    attempt_no integer CHECK (attempt_no > 0),
    batch_id text NOT NULL,
    employee_id text NOT NULL REFERENCES employee,
    instrument_id text NOT NULL REFERENCES instrument,
    started_at timestamptz NOT NULL,
    finished_at timestamptz NOT NULL CHECK (finished_at >= started_at),
    outcome text NOT NULL CHECK (outcome IN ('pass','fail')),
    repeat_reason text,
    PRIMARY KEY (request_id, attempt_no),
    CHECK (attempt_no = 1 OR nullif(btrim(repeat_reason),'') IS NOT NULL)
);
CREATE INDEX attempt_batch ON analysis_attempt(batch_id);
CREATE TABLE supply (
    supply_id text PRIMARY KEY,
    supply_name text NOT NULL,
    lot_number text NOT NULL,
    expiration_date date,
    quantity integer NOT NULL CHECK (quantity >= 0),
    location_id varchar(10) NOT NULL REFERENCES location
);
CREATE TABLE sample_supply (
    sample_id varchar(20) REFERENCES sample,
    supply_id text REFERENCES supply,
    units_used integer NOT NULL CHECK (units_used > 0),
    PRIMARY KEY (sample_id, supply_id)
);
COMMIT;
