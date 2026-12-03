#!/bin/bash
# Minimal stand-in for the official postgres image entrypoint (POSTGRES_USER / POSTGRES_PASSWORD /
# POSTGRES_DB), with TLS enabled as on Amazon RDS. Built locally because Docker Hub is not reachable.
set -e
[ "${1:-}" = "postgres" ] && shift
PGBIN=/usr/lib/postgresql/16/bin
export PGDATA="${PGDATA:-/var/lib/postgresql/data}"
POSTGRES_USER="${POSTGRES_USER:-postgres}"
POSTGRES_DB="${POSTGRES_DB:-$POSTGRES_USER}"
mkdir -p "$PGDATA" /var/run/postgresql && chown -R postgres:postgres "$PGDATA" /var/run/postgresql && chmod 700 "$PGDATA"
as_pg() { setpriv --reuid=postgres --regid=postgres --init-groups "$@"; }
if [ ! -s "$PGDATA/PG_VERSION" ]; then
  echo "${POSTGRES_PASSWORD:-postgres}" > /tmp/pwfile && chown postgres /tmp/pwfile
  as_pg $PGBIN/initdb -D "$PGDATA" --username="$POSTGRES_USER" --pwfile=/tmp/pwfile >/dev/null
  rm -f /tmp/pwfile
  openssl req -new -x509 -days 365 -nodes -subj "/CN=floci-rds" -keyout "$PGDATA/server.key" -out "$PGDATA/server.crt" >/dev/null 2>&1
  chown postgres:postgres "$PGDATA"/server.* && chmod 600 "$PGDATA/server.key"
  { echo "listen_addresses = '*'"; echo "ssl = on"; } >> "$PGDATA/postgresql.conf"
  echo "host all all all scram-sha-256" >> "$PGDATA/pg_hba.conf"
  as_pg $PGBIN/pg_ctl -D "$PGDATA" -o "-c listen_addresses=''" -w start >/dev/null
  if [ "$POSTGRES_DB" != "postgres" ]; then
    as_pg $PGBIN/psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres -c "CREATE DATABASE \"$POSTGRES_DB\"" >/dev/null
  fi
  for f in /docker-entrypoint-initdb.d/*; do
    case "$f" in
      *.sh)  echo "running $f"; bash "$f" ;;
      *.sql) echo "running $f"; as_pg $PGBIN/psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -f "$f" >/dev/null ;;
    esac
  done
  as_pg $PGBIN/pg_ctl -D "$PGDATA" -m fast -w stop >/dev/null
fi
exec setpriv --reuid=postgres --regid=postgres --init-groups $PGBIN/postgres -D "$PGDATA" "$@"
