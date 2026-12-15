BEGIN;
SET LOCAL search_path = lims, pg_catalog;
SET LOCAL TIME ZONE 'UTC';
INSERT INTO employee VALUES
 ('E1','Jordan','Reed','Project manager','2019-05-10'),
 ('E2','Ali','Lane','Analyst','2022-09-01'),
 ('E3','Taylor','Bell','Receiving','2024-03-01');
INSERT INTO project VALUES
 ('P1','Alex Rivera','E1','2025-12-14','data review',NULL),
 ('P2','Alex Rivera','E1','2025-12-17','sample analysis',NULL),
 ('P3','Sam Lee','E1','2025-12-18','not started',NULL),
 ('P4','Pat Fox','E1','2025-12-12','complete','2025-12-12 17:00');
INSERT INTO location VALUES
 ('L001','Refrigerator 03','Receiving','Refrigerated Storage'),
 ('L002','Bench 04','Organic Chemistry','Analytical Bench'),
 ('L003','Cabinet 12','Receiving','Ambient Storage'),
 ('L004','Bench 07','Organic Chemistry','Analytical Bench');
INSERT INTO sample VALUES
 ('S001','P1','MW-04','Groundwater','2025-12-11 08:00',NULL),
 ('S002','P2',NULL,'Soil','2025-12-11 09:00',NULL),
 ('S003','P2','MW-04','Groundwater','2025-12-11 10:00',NULL),
 ('S004','P4','SW-01','Surface Water','2025-12-11 07:00',NULL),
 ('S005','P2','MW-06','Groundwater','2025-12-12 08:00',NULL);
INSERT INTO container VALUES
 ('C001','S001'),('C002','S001'),('C003','S002'),('C004','S003'),('C005','S004');
INSERT INTO container_movement
 (container_id,location_id,employee_id,moved_at,reason,late_entry_reason)
SELECT c.container_id,'L001','E3',s.received_at,'Receipt','Historical demo import'
FROM container c JOIN sample s USING(sample_id);
INSERT INTO container_movement
 (container_id,location_id,employee_id,moved_at,reason,late_entry_reason) VALUES
 ('C001','L004','E2','2025-12-11 11:00','Transfer','Historical demo import'),
 ('C001','L002','E3','2025-12-11 09:00','Transfer','Missed scan');
INSERT INTO container_custody (container_id,actor_id,custodian_id,changed_at) VALUES
 ('C001','E3','E3','2025-12-11 09:00'),('C001','E3','E2','2025-12-11 11:15');
INSERT INTO instrument VALUES
 ('I1','A','ready','2025-01-01','2026-01-01'),('I2','B','ready','2025-01-01','2026-01-01');
INSERT INTO instrument_downtime VALUES
 ('I1','2025-12-10 09:00','2025-12-10 12:00'),('I1','2025-12-10 11:00','2025-12-10 13:00');
INSERT INTO supply VALUES ('T1','Labels','LOT1',NULL,500,'L003');
INSERT INTO sample_supply SELECT sample_id,'T1',count(*) FROM container GROUP BY sample_id;
INSERT INTO analysis_request VALUES
 ('R1','S001','A','2025-12-11 08:00'),('R2','S001','B','2025-12-11 08:00'),
 ('R3','S002','A','2025-12-11 09:00'),('R4','S003','A','2025-12-11 10:00'),
 ('R5','S004','B','2025-12-11 07:00');
INSERT INTO analysis_attempt VALUES
 ('R1',1,'B1','E2','I1','2025-12-11 11:00','2025-12-11 12:00','fail',NULL),
 ('R1',2,'B2','E2','I1','2025-12-11 14:00','2025-12-11 16:00','pass','Review requested'),
 ('R2',1,'B3','E2','I2','2025-12-11 09:00','2025-12-11 10:00','pass',NULL),
 ('R4',1,'B1','E2','I1','2025-12-11 11:00','2025-12-11 12:00','pass',NULL),
 ('R5',1,'B3','E2','I2','2025-12-11 09:00','2025-12-11 10:00','pass',NULL);
COMMIT;
