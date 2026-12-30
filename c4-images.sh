# c4-images.sh c4ix|c4ix64 -- PostgreSQL's part of c4's build-images.sh (c4ix), which
# sources it from c4's root (ports/README.md in c4): the objects c4.mk compiled (gcc's, or
# c4lc's with PG_COMPILER=c4lc: .postgres/compiler says which) linked against the libc just
# built, and laid out as /usr/pgsql (build.py --steps link --stage), then put on the disk as
# c4ix.vfs.txt names them: the nine programs as c4ix-postgres*.c4r, share and lib as
# c4ix-postgres/, folders read when first looked in. 32-bit only: the 64-bit disk has none.
case "$1" in
c4ix)
    rm -rf $DISK/c4ix-postgres*.c4r $DISK/c4ix-postgres
    PGC=$(cat .postgres/compiler 2>/dev/null)
    if [ -n "$PGC" ] && [ -f .postgres/$PGC/.objs ] && [ -f $PB/lib/libc.c4s ]; then
        say "linking PostgreSQL for C4IX ($PGC)"
        LG=; [ $PGC = gcc ] && LG="--libgcc .postgres/libgcc"
        python3 -I ports/postgres/c4/build.py --src ports/postgres --work .postgres/$PGC --compiler $PGC \
            --cc unused --rlink ./c4rlink32 --libc $PB/lib/libc.c4s $LG \
            --steps link --stage .postgres/$PGC/pgsql > .postgres/$PGC/link.log 2>&1 ||
            { echo "postgres: the link failed:"; tail -5 .postgres/$PGC/link.log; exit 1; }
        for p in .postgres/$PGC/pgsql/bin/*; do
            n=$(basename $p)
            if [ $n = postgres ]; then cp $p $DISK/c4ix-postgres.c4r; else cp $p $DISK/c4ix-postgres-$n.c4r; fi
        done
        mkdir -p $DISK/c4ix-postgres
        cp -r .postgres/$PGC/pgsql/share .postgres/$PGC/pgsql/lib $DISK/c4ix-postgres/
    fi ;;
esac
