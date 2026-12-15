# Laboratory LIMS Database

A PostgreSQL portfolio project for tracing individual containers and reporting on laboratory operations. All records are synthetic.

[Run the demo and explore the reports](postgresql/README.md) · [See the verification run](https://github.com/ShilohCadere/laboratory-lims-database/actions/runs/49625443995)

## What happens when a scan arrives late?

An employee records a container at Bench 07 at 11:00. A missed scan from Bench 04 at 09:00 arrives later. The lookup still returns Bench 07, and both events remain available for review. A custody handoff can occur without a physical move.

The [schema](postgresql/schema.sql) stores movements and custody separately. The [reporting views](postgresql/reports.sql) derive current state, find missing records and summarize deadlines, queue times, repeated work, turnaround and instrument downtime. A [Python exporter](postgresql/report.py) writes a consistent CSV snapshot. The [test suite](postgresql/test.sql) checks database behavior against [synthetic records](postgresql/demo.sql).

## Original Oracle project

This branch is a requirements-driven rebuild. The [2022 requirements](LIMS%20Requirements.docx), [historical ERD](docs/LIMS_ERD.png) and [Oracle execution transcript](oracle_lims_schema.sql) describe the earlier design. The transcript cannot recreate the Oracle database. The historical ERD does not describe the new PostgreSQL schema.

Shiloh Cadere
