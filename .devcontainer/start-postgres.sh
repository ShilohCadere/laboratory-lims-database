#!/usr/bin/env bash
set -euo pipefail
export PGHOST="$HOME/.lims-postgres" PGUSER="$(id -un)" PGDATABASE=lims
mkdir -p "$PGHOST"
chmod 700 "$PGHOST"
exec 9>"$PGHOST/start.lock"
flock -w 180 9
if ! compgen -G '/usr/lib/postgresql/*/bin/initdb' >/dev/null || ! command -v psql >/dev/null; then
    echo "Installing PostgreSQL for this workspace..."
    sources=(-o Dir::Etc::sourceparts=- -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/debian.sources)
    sudo -n apt-get "${sources[@]}" -o Acquire::Retries=2 -o Acquire::http::Timeout=20 update
    sudo -n env DEBIAN_FRONTEND=noninteractive apt-get "${sources[@]}" -o DPkg::Lock::Timeout=90 install -y --no-install-recommends postgresql-15 postgresql-client-15
fi
data="$PGHOST/data"
if [[ -s "$data/PG_VERSION" ]]; then
    version=$(cat "$data/PG_VERSION")
else
    version=$(ls -1 /usr/lib/postgresql | sort -V | tail -1)
fi
export PATH="/usr/lib/postgresql/$version/bin:$PATH"
if [[ ! -f "$data/PG_VERSION" ]]; then
    initdb -D "$data" --auth-local=peer --auth-host=reject --encoding=UTF8 --locale=C.UTF-8
fi
if ! pg_ctl -D "$data" status >/dev/null; then
    pg_ctl -D "$data" -l "$PGHOST/server.log" -o "-c listen_addresses='' -k $PGHOST" -w start 9>&-
fi
exists=$(psql -XAt -v ON_ERROR_STOP=1 -d postgres -c "SELECT 1 FROM pg_database WHERE datname = 'lims'")
if [[ "$exists" != 1 ]]; then
    createdb lims
fi
psql -X -v ON_ERROR_STOP=1 -c 'SELECT current_database(), current_user, version();'
