#!/bin/ash
# pg-run.sh -- run by C4IX's ash as root from the test disk (test-postgres.sh): the
# PostgreSQL install at /mnt/a/pgroot's path (/usr/pgsql, the disk's, or /mnt/a/pg). A user
# to run the server, initdb, the server on 127.0.0.1, psql, regression batch A (the tests in
# /mnt/a/tests.txt), a short pgbench, and a stop.
# Each step's line starts with "PG " for the host to read.
R=$(cat /mnt/a/pgroot 2>/dev/null || echo /mnt/a/pg)
B=$R/bin
ulimit -s 4096
adduser -D -H -s /bin/ash postgres
chmod 1777 /tmp
mkdir /mnt/a/pgdata /mnt/a/pglog 2>/dev/null
chown postgres /mnt/a/pgdata /mnt/a/pglog
chmod 700 /mnt/a/pgdata
P() { su -s /bin/ash -c "export PATH=$B:/usr/busybox/mmu/bin:/usr/busybox/bin:\$PATH; $*" postgres; }
P "initdb -D /mnt/a/pgdata -U postgres --no-locale -E UTF8 --no-sync --no-instructions -c shared_buffers=16MB -c max_connections=12" > /mnt/a/pglog/initdb.out 2>&1
echo "PG initdb rc=$?"
tail -2 /mnt/a/pglog/initdb.out
P "pg_ctl -D /mnt/a/pgdata -l /mnt/a/pglog/pg.log -w -t 900 -o \"-c listen_addresses=127.0.0.1 -c unix_socket_directories=''\" start" > /dev/null 2>&1
echo "PG start rc=$?"
Q="-h 127.0.0.1 -U postgres"
P "psql $Q -d postgres -X -At -c 'select version()' -c 'select 6 * 7'" | sed 's/^/PG psql: /'
P "cd /mnt/a/pglog && pg_regress --inputdir=/mnt/a/pg/regress --outputdir=/mnt/a/pglog/r --bindir=$B --dlpath=$R/lib --host=127.0.0.1 --port=5432 $(cat /mnt/a/tests.txt)" > /mnt/a/pglog/regress.out 2>&1
echo "PG regress rc=$?"
grep -E "^(ok|not ok)|tests passed|failed" /mnt/a/pglog/regress.out | sed 's/^/PG regress: /' | tail -30
P "createdb $Q bench && pgbench $Q -i -s 1 -q bench" > /mnt/a/pglog/bench.out 2>&1
echo "PG pgbench-init rc=$?"
P "pgbench $Q -c 1 -T 20 bench" > /mnt/a/pglog/bench2.out 2>&1
echo "PG pgbench rc=$?"
grep -E "^tps|transactions actually processed|failed" /mnt/a/pglog/bench2.out | sed 's/^/PG pgbench: /'
P "pg_ctl -D /mnt/a/pgdata -w -t 600 -m fast stop" > /dev/null 2>&1
echo "PG stop rc=$?"
