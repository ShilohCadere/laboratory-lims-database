# Find a sample and review the workload

This PostgreSQL 15 project rebuilds selected parts of the [ETI requirements](../LIMS%20Requirements.docx) with synthetic records. The original model kept a snapshot. Here, one sample can have several containers, each with independent movement and custody histories.

## Reproduce the demo

Use an empty practice database with PostgreSQL 15, psql and Python 3.9 or later. In the [branch Codespace](https://codespaces.new/ShilohCadere/laboratory-lims-database/tree/postgresql-rebuild), wait for the startup script to print the server version. From the repository root, run

```sh
cd postgresql
psql -X -v ON_ERROR_STOP=1 -f schema.sql -f reports.sql -f demo.sql -f test.sql
python3 report.py /tmp/lims-demo --as-of 2025-12-15
```

The installer creates the lims schema and stops if it exists. It never drops existing data. The tests expect the original fixture and roll back their test rows. To repeat them, run only test.sql. Choose a new export directory for each snapshot. Python uses psql and its normal PG connection settings. The exporter uses one read-only transaction and UTC timestamps.

## Trace a sample

```sql
SELECT container_id, location_name, custodian, needs_review
FROM lims.container_lookup
WHERE sample_id = 'S001'
ORDER BY container_id;
```

| Container | Current location | Custodian | Needs review |
| --- | --- | --- | --- |
| C001 | Bench 07 | Ali Lane | No |
| C002 | Refrigerator 03 | Unassigned | No |

The 09:00 scan for C001 was entered after the 11:00 scan. Ordering by movement time keeps the container at Bench 07. Its 11:15 custody handoff changes responsibility independently.

- Register a container and its first movement in one transaction. The database checks for a location at commit.
- A trigger stamps submission time. The demo requires a reason when a movement is over one minute late. This tolerance is a prototype assumption. The database rejects events before sample receipt or in the future.
- Insert a replacement movement with corrects_id and a reason to amend an error. The original remains in history. Equal effective times use the higher movement ID provisionally and appear in the exception report.
- A null custodian records release. Stored employee IDs describe the participants. This prototype has no authenticated scanner or approval workflow.

## Read the CSV reports

| File | Definition and demo result |
| --- | --- |
| containers.csv | One row per registered container. Five rows, including two for S001. |
| exceptions.csv | S002 lacks a customer identifier and S005 lacks a container. Also checks movement conflicts and analysis chronology. |
| deadlines.csv | Open projects overdue or due within three calendar days, inclusive. P1 is overdue and P2 and P3 are due soon. The date option sets this comparison only. It does not reconstruct past project statuses. |
| analysis.csv | Mean time from request to first recorded start by analysis type. Type A averages 2 hours and has one request waiting. Requests without attempts are counted separately. This measures one queue, not every processing stage. |
| repeats.csv | One row per attempt numbered above one, with its reason. R1 has one extra attempt. |
| turnaround.csv | Time from receipt until every requested analysis has a first pass. Each completed sample contributes once. The two completed groundwater samples average 5 hours. Delivery time is excluded. |
| downtime.csv | Total recorded hours per instrument across closed intervals. Two overlapping entries for I1 cover 4 distinct hours. |

The fixture uses short identifiers and historical UTC dates for reproducibility. The database stores project owners, sample identifiers, analysis requests, batches, employees, instrument status, calibration dates, supply lots and usage. Inventory counts are snapshots. The reports do not infer inventory balances from usage.

## Verification

[PostgreSQL test run](https://github.com/ShilohCadere/laboratory-lims-database/actions/runs/49625443995) covers 24 SQL checks and row counts for seven CSV exports. The disposable CI service is separate from any personal Codespace. The fixture demonstrates behavior, not production throughput or regulatory compliance.
