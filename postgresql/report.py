"""Export a consistent snapshot through psql using the current PG environment."""
import argparse
import subprocess
from datetime import date
from pathlib import Path

QUERIES = {
    "containers": "SELECT * FROM lims.container_lookup ORDER BY sample_id, container_id",
    "exceptions": "SELECT * FROM lims.exceptions ORDER BY sample_id, issue, record_id",
    "deadlines": "SELECT * FROM lims.deadline_watch(DATE '{day}') ORDER BY due_date, project_id",
    "analysis": "SELECT * FROM lims.analysis_summary ORDER BY analysis_type",
    "repeats": """SELECT request_id,attempt_no,repeat_reason FROM lims.analysis_attempt
                  WHERE attempt_no > 1 ORDER BY request_id,attempt_no""",
    "turnaround": "SELECT * FROM lims.turnaround ORDER BY sample_type",
    "downtime": "SELECT * FROM lims.downtime ORDER BY hours_down DESC,instrument_id",
}


def export(folder, day):
    folder.mkdir(parents=True, exist_ok=False)
    commands = ["BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;",
                "SET LOCAL TIME ZONE 'UTC';"]
    for name, query in QUERIES.items():
        commands.append(f"\\o {name}.csv")
        commands.append(query.format(day=day.isoformat()) + ";")
    commands.append("\\o")
    commands.append("COMMIT;")
    subprocess.run(["psql", "-Xq", "--csv", "-v", "ON_ERROR_STOP=1"],
                   input="\n".join(commands) + "\n", cwd=folder, text=True, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="New output directory")
    parser.add_argument("--as-of", type=date.fromisoformat, default=date.today(),
                        help="Deadline reference date in YYYY-MM-DD format")
    args = parser.parse_args()
    export(args.folder, args.as_of)
