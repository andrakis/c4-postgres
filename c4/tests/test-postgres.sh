#!/bin/bash
# test-postgres.sh PGSQL WORK -- PostgreSQL in 32-bit C4IX (c4pc-host --mmu, this tree's
# images): PGSQL, an install as build.py --stage lays it out (bin, share, lib), as /mnt/a/pg
# on a test disk, or with PGSQL "disk" the images' own /usr/pgsql; the regression tests' files
# from the fork's own tree (src/test/regress) on the test disk; and c4/tests/pg-run.sh run
# there by ash: initdb, the server, psql, regression batch A, a short pgbench. Passes when each step does and every regression test is ok. Run from c4's
# root; WORK is a scratch folder, left with out.txt (and without its disk) at the end.
# PG_IMAGES: the images (src/c4bb/images); PG_LIBC: a libc.c4s put over the images' /lib one
# first, for a libc not in them yet; PG_TIMEOUT, PG_MEM: the run's limit and memory.
set -u
PGSQL=$1; W=$2
I=${PG_IMAGES:-src/c4bb/images}
T=$(dirname $0)
R=$T/../../src/test/regress
fail=0
rm -rf $W && mkdir -p $W/disk/pg/regress
if [ "$PGSQL" = disk ]; then echo /usr/pgsql > $W/disk/pgroot
else cp -a $PGSQL/bin $PGSQL/share $PGSQL/lib $W/disk/pg/; echo /mnt/a/pg > $W/disk/pgroot; fi
cp -a $R/sql $R/expected $R/data $R/parallel_schedule $R/resultmap $W/disk/pg/regress/
cp $T/pg-run.sh $W/disk/run.sh
L=
if [ -n "${PG_LIBC:-}" ]; then cp $PG_LIBC $W/disk/libc.c4s; L='cp /mnt/a/libc.c4s /lib/libc.c4s\n'; fi
echo "test_setup boolean char name varchar text int2 int4 int8 oid float4 float8 bit numeric txid uuid enum money rangetypes pg_lsn regproc" > $W/disk/tests.txt
mke2fs -q -t ext2 -b 4096 -N 200000 -d $W/disk $W/disk.img 1024M || exit 1
rm -rf $W/disk
printf "wait 4\nmount hd0 /mnt/a\n${L}cd /mnt/a\nash /mnt/a/run.sh < /dev/null 2>&1\necho \"== end\"\nsync\nexit\n" > $W/cmds.txt
t0=$(date +%s)
timeout -k 5 ${PG_TIMEOUT:-3600} ./c4pc-host --mmu -m ${PG_MEM:-512} -d $I/disk --disk $W/disk.img $I/c4ix32.c4r < $W/cmds.txt 2>&1 | tr -d '\r' > $W/out.txt
echo "  ---   postgres: c4pc-host ${PIPESTATUS[0]}, $(( $(date +%s) - t0 )) s"
rm -f $W/disk.img
grep '^PG ' $W/out.txt
for s in initdb start regress pgbench-init pgbench scripts stop; do
  grep -q "^PG $s rc=0" $W/out.txt || { echo "  FAIL  postgres: $s"; fail=1; }
done
n=$(grep -c '^PG regress: ok' $W/out.txt); bad=$(grep -c '^PG regress: not ok' $W/out.txt)
[ "$n" -ge 21 ] && [ "$bad" = 0 ] || { echo "  FAIL  postgres: regression batch A, $n ok, $bad not"; fail=1; }
grep -n 'c4ix: task.*\(fault\|killed\)\|panic' $W/out.txt | head -5
[ $fail = 0 ] && echo "  ok    postgres: initdb, server, psql, batch A ($n ok), pgbench, createuser to dropuser"
exit $fail
