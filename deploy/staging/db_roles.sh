#!/usr/bin/env bash
# Least-privilege database roles. Safe to run any number of times; run by bootstrap, migrate.sh, deploy_update.sh and
# rollback.sh (after a database restore).
#   fixkaro        the Postgres bootstrap superuser (it cannot be demoted): backups, restores and monitoring only
#   fixkaro_owner  owns the schema: migrations only
#   fixkaro_app    what the backend connects as: reads and writes rows, cannot create, alter or drop anything
# Passwords are generated here, kept in staging.env (mode 600) and reach psql on stdin: never printed or in argv.
set -euo pipefail
set +x
umask 077
cd "$(dirname "$0")"
DB="${FIXKARO_DB:-fixkaro}"

[ -f staging.env ] || { echo "FAIL: staging.env missing"; exit 1; }
m="$(stat -c %a staging.env)"
[ $(( 8#$m & 8#077 )) -eq 0 ] || { echo "FAIL: staging.env is mode $m (readable by others): chmod 600 staging.env"; exit 1; }

get() { awk -v k="$1" 'index($0, k"=")==1 { sub(/\r$/, ""); print substr($0, length(k)+2); exit }' staging.env; }
ensure_password() {  # ensure_password KEY : generate one unless a value is already there
  local v new tmp
  v="$(get "$1")"
  if [ -z "${v}" ] || [ "${v}" = CHANGE_ME ]; then
    new="$(openssl rand -hex 24)"
    tmp="$(mktemp)"
    NEWVAL="${new}" K="$1" awk 'BEGIN{k=ENVIRON["K"];v=ENVIRON["NEWVAL"]} index($0,k"=")==1{if(!done)print k"="v;done=1;next}{print} END{if(!done)print k"="v}' staging.env > "${tmp}"
    cat "${tmp}" > staging.env; rm -f "${tmp}"   # same file: owner and mode stay
    echo "generated $1 in staging.env (not shown)"
  fi
  [[ "$(get "$1")" =~ ^[0-9a-f]{32,}$ ]] || { echo "FAIL: $1 must be hex, 32 characters or more (it sits in a URL): remove the line and run this again"; exit 1; }
}
ensure_password DB_OWNER_PASSWORD
ensure_password DB_APP_PASSWORD
OWNER_PW="$(get DB_OWNER_PASSWORD)"; APP_PW="$(get DB_APP_PASSWORD)"
[ "${OWNER_PW}" != "${APP_PW}" ] && [ "${APP_PW}" != "$(get POSTGRES_PASSWORD)" ] && [ "${OWNER_PW}" != "$(get POSTGRES_PASSWORD)" ] \
  || { echo "FAIL: DB_OWNER_PASSWORD, DB_APP_PASSWORD and POSTGRES_PASSWORD must all differ"; exit 1; }

{
  printf "\\\\set owner_pw '%s'\n\\\\set app_pw '%s'\n" "${OWNER_PW}" "${APP_PW}"
  cat <<'SQL'
-- a failing statement must not put a password into the server log
SET log_statement = 'none';
SET log_min_error_statement = 'panic';
SELECT 'CREATE ROLE fixkaro_owner' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fixkaro_owner') \gexec
SELECT 'CREATE ROLE fixkaro_app' WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'fixkaro_app') \gexec
ALTER ROLE fixkaro_owner WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'owner_pw';
ALTER ROLE fixkaro_app WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'app_pw';
BEGIN;
REVOKE ALL ON DATABASE :"DBNAME" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"DBNAME" TO fixkaro_owner, fixkaro_app;
ALTER SCHEMA public OWNER TO fixkaro_owner;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO fixkaro_app;
-- everything made so far (by the superuser, or restored from a dump) moves to the owner role; a sequence that belongs
-- to a column follows its table
SELECT format('ALTER %s %s OWNER TO fixkaro_owner',
         CASE c.relkind WHEN 'S' THEN 'SEQUENCE' WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'TABLE' END, c.oid::regclass)
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm', 'S') AND c.relowner <> 'fixkaro_owner'::regrole
   AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
                      AND (d.deptype = 'e' OR (c.relkind = 'S' AND d.deptype IN ('a', 'i'))))
 ORDER BY (c.relkind = 'S') \gexec
SELECT format('ALTER TYPE %s OWNER TO fixkaro_owner', t.oid::regtype)
  FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace
 WHERE n.nspname = 'public' AND t.typtype IN ('e', 'd') AND t.typowner <> 'fixkaro_owner'::regrole
   AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_type'::regclass AND d.objid = t.oid AND d.deptype = 'e') \gexec
SELECT format('ALTER ROUTINE %s OWNER TO fixkaro_owner', p.oid::regprocedure)
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE n.nspname = 'public' AND p.proowner <> 'fixkaro_owner'::regrole
   AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid AND d.deptype = 'e') \gexec
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO fixkaro_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO fixkaro_app;
ALTER DEFAULT PRIVILEGES FOR ROLE fixkaro_owner IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO fixkaro_app;
ALTER DEFAULT PRIVILEGES FOR ROLE fixkaro_owner IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO fixkaro_app;
-- the app only reads the migration history (/ready)
SELECT 'REVOKE INSERT, UPDATE, DELETE ON public._prisma_migrations FROM fixkaro_app' WHERE to_regclass('public._prisma_migrations') IS NOT NULL \gexec
COMMIT;
SQL
} | docker compose --env-file staging.env exec -T postgres psql -X -q -U fixkaro -d "${DB}" -v ON_ERROR_STOP=1 > /dev/null \
  || { echo "FAIL: could not set up the database roles (is postgres up and healthy?)"; exit 1; }
echo "OK: database roles: the app has data access only, migrations run as the owner role"
