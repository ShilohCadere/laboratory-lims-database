#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/lib/postgresql/15/bin:$PATH"
export PGHOST="$HOME/.lims-postgres" PGUSER=vscode PGDATABASE=lims
if [[ ! -x /usr/lib/postgresql/15/bin/initdb || ! -x /usr/lib/postgresql/15/bin/psql ]]; then
    echo "Installing PostgreSQL 15 for this container..."
    sudo -n apt-get -o Acquire::Retries=2 -o Acquire::http::Timeout=20 update
    sudo -n env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=60 install -y --no-install-recommends postgresql-15 postgresql-client-15
fi
data="$PGHOST/data"
mkdir -p "$PGHOST"
chmod 700 "$PGHOST"
if [[ ! -f "$data/PG_VERSION" ]]; then
    initdb -D "$data" --auth-local=peer --auth-host=reject --encoding=UTF8 --locale=C.UTF-8
fi
if ! pg_ctl -D "$data" status >/dev/null; then
    pg_ctl -D "$data" -l "$PGHOST/server.log" -o "-c listen_addresses='' -k $PGHOST" -w start
fi
exists=$(psql -XAt -v ON_ERROR_STOP=1 -d postgres -c "SELECT 1 FROM pg_database WHERE datname = 'lims'")
if [[ "$exists" != 1 ]]; then
    createdb lims
fi
psql -X -v ON_ERROR_STOP=1 -c 'SELECT current_database(), current_user, version();'
