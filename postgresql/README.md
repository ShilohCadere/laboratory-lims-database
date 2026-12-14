# LIMS rebuild in PostgreSQL

This branch starts a fresh design from [ETI's original requirements](../LIMS%20Requirements.docx). The Oracle transcript is historical reference material. This starter provides an empty database and a first exercise. Use synthetic records only.

## Start a session

[Open the rebuild branch in Codespaces](https://codespaces.new/ShilohCadere/laboratory-lims-database/tree/postgresql-rebuild). The editor opens first. PostgreSQL setup runs after attachment and prints the server version when ready. Reconnecting checks the existing database. To check the session, run the following in the terminal.

```sh
psql -c 'SELECT current_database(), current_user;'
```

Expect `lims` and `codespace`. Run `psql` for interactive SQL and `\q` to exit. The development server uses a private Unix socket with peer authentication. Restarting the container reuses the database. Rebuilding or deleting the container can erase it. Commit your SQL and synthetic fixtures so you can recreate your work.

## Exercise 1 · Projects and samples

The requirements say a new project may have zero samples. Each sample must belong to exactly one project. Analysts need the project's liaison. The document suggests using the liaison name as a foreign key. It gives no guarantee that a liaison is unique.

Consider these synthetic records.

| Project | Liaison | Samples |
| --- | --- | --- |
| 101 | Alex Rivera | 501, 502 |
| 102 | Alex Rivera | 503 |
| 103 | Morgan Lee | None |

1. Sketch both tables. Mark primary keys, foreign keys, and required fields. Explain which field lets an analyst find the correct liaison even after a name correction.
2. Write a minimal prototype in `postgresql/01_projects_samples.sql`. Limit this exercise to identifiers, the liaison, and the relationship. Full project fields and the required employee assignment remain for later work.
3. Run `psql -X -v ON_ERROR_STOP=1 -f postgresql/01_projects_samples.sql` from the repository root. Use a fresh database for the first run.
4. Write a report returning one row per project with its liaison and sample count. Expect counts of 2, 1, and 0 for projects 101, 102, and 103 respectively.
5. Test invalid inserts individually. A duplicate sample ID, a missing project reference, and a reference to project 999 must each fail. Correct the liaison for project 101 only and verify that sample 503 still resolves to Alex Rivera.

Keep the prototype separate from the original files. Before expanding it, document any conflicts between the written business rules and the relationship labels. The original model captures the latest state only. Historical reporting would require a separate design decision.
