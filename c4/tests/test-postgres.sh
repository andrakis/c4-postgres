#!/bin/bash
# test-postgres.sh BIN STAGE WORK -- PostgreSQL in 32-bit C4IX (c4pc-host --mmu, this tree's
# images): BIN's programs (build.py's NAME.c4r) with STAGE's share, regress and lib (the
# install's arch-independent part) as /mnt/a/pg on a test disk, and c4/tests/pg-run.sh run there
# by ash: initdb, the server, psql, regression batch A, a short pgbench. Passes when each step
# does and every regression test is ok. Run from c4's root; WORK is a scratch folder.
set -u
BIN=$1; STAGE=$2; W=$3
I=${PG_IMAGES:-src/c4bb/images}
T=$(dirname $0)
fail=0
rm -rf $W && mkdir -p $W/disk/pg/bin
for p in $BIN/*.c4r; do n=$(basename $p .c4r); cp $p $W/disk/pg/bin/$n; chmod 755 $W/disk/pg/bin/$n; done
cp -a $STAGE/share $STAGE/regress $STAGE/lib $W/disk/pg/
cp $T/pg-run.sh $W/disk/run.sh
echo "test_setup boolean char name varchar text int2 int4 int8 oid float4 float8 bit numeric txid uuid enum money rangetypes pg_lsn regproc" > $W/disk/tests.txt
mke2fs -q -t ext2 -b 4096 -N 200000 -d $W/disk $W/disk.img 1024M || exit 1
rm -rf $W/disk
printf 'wait 4\nmount hd0 /mnt/a\ncd /mnt/a\nash /mnt/a/run.sh < /dev/null 2>&1\necho "== end"\nsync\nexit\n' > $W/cmds.txt
t0=$(date +%s)
timeout -k 5 ${PG_TIMEOUT:-3600} ./c4pc-host --mmu -m ${PG_MEM:-512} -d $I/disk --disk $W/disk.img $I/c4ix32.c4r < $W/cmds.txt 2>&1 | tr -d '\r' > $W/out.txt
echo "  ---   postgres: c4pc-host ${PIPESTATUS[0]}, $(( $(date +%s) - t0 )) s"
grep '^PG ' $W/out.txt
for s in initdb start regress pgbench-init pgbench stop; do
  grep -q "^PG $s rc=0" $W/out.txt || { echo "  FAIL  postgres: $s"; fail=1; }
done
n=$(grep -c '^PG regress: ok' $W/out.txt); bad=$(grep -c '^PG regress: not ok' $W/out.txt)
[ "$n" -ge 21 ] && [ "$bad" = 0 ] || { echo "  FAIL  postgres: regression batch A, $n ok, $bad not"; fail=1; }
grep -n 'c4ix: task.*\(fault\|killed\)\|panic' $W/out.txt | head -5
[ $fail = 0 ] && echo "  ok    postgres: initdb, server, psql, batch A ($n ok), pgbench"
exit $fail
