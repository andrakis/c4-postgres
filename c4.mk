# c4.mk -- PostgreSQL's part of c4's Makefile. c4 includes it from
# ports/postgres/c4.mk, its submodule, and runs it from c4's root, with c4's
# tools and variables (ports/README.md in c4). Without it, c4 builds
# everything else, and test-postgres says it was skipped.
#
# PostgreSQL 17.12 for 32-bit C4IX (c4/README.md): c4/build.py replays the
# release's own build (c4/plan) with C4IX's configure answers (c4/config) and
# the files the host's build generates (c4/gen). Its 1,067 units are
# compiled here, as a port's objects (PORT_OBJS, which c4bb-images builds);
# c4-images.sh links its 9 programs against the libc the images build makes,
# and puts /usr/pgsql on the 32-bit disk (c4ix.vfs.txt). pkgs/postgres.txt
# in c4 makes it a package too.
#
# The compiler (c4's plan-gccpkg): gcc's C4 target ($(C4_GCC)), -Os, with
# PostgreSQL's own -fwrapv -fno-strict-aliasing -fexcess-precision=standard;
# PG_COMPILER=c4lc builds the disk's with c4lc instead (round 4's line: 32
# million cells, 1 GB for gram.c), and test-postgres-c4lc keeps that build
# tested. gcc's programs link libgcc's members too (.postgres/libgcc). A host
# without gcc stops: the same program must not be one compiler's here and
# another's there. build.py runs each unit in its own directory of the tree,
# so the compilers' paths are absolute.
PG           := ports/postgres
PG_COMPILER  ?= gcc
PG_JOBS      ?= 3
PG_C4LC_JOBS ?= 2
PG_LINKLIBC  := src/c4bb/images/build/lib/libc.c4s
PG_GCC_CC    := $(C4_GCC) -Os -std=gnu11 -w -fwrapv -fno-strict-aliasing -fexcess-precision=standard \
                -isystem $(CURDIR)/src/c4ix/libc/include
PG_C4LC_CC   := $(CURDIR)/c4sc-host32 -c 32000000 compile -O -conforming -fno-builtin -c \
                -D __C4IX_UNSIGNED_SIZE_T=1 -I $(CURDIR)/src/c4ix/libc/include
PG_NOGCC     := echo "postgres: no c4-elf-gcc here (C4_GCC, plan-gccpkg); PG_COMPILER=c4lc builds it with c4lc"; exit 1
PG_DEPS      := $(PG)/c4/plan/units.tsv $(PG)/c4/plan/srclinks.txt $(wildcard $(PG)/c4/*.py $(PG)/c4/*.c) \
                $(wildcard src/c4ix/libc/include/*.h src/c4ix/libc/include/sys/*.h)

# .postgres/COMPILER/.objs: the tree and the units (build.py --steps compile);
# .postgres/compiler names the one c4-images.sh links. After a change to
# PostgreSQL's own sources, make -B it: only c4/'s files and libc's headers
# are followed
.postgres/compiler: FORCE
	@mkdir -p .postgres
	@[ "$$(cat $@ 2>/dev/null)" = $(PG_COMPILER) ] || echo $(PG_COMPILER) > $@
.postgres/gcc/.objs: $(PG_DEPS)
	@[ -x "$(C4_GCC)" ] || { $(PG_NOGCC); }
	@rm -rf .postgres/libgcc && mkdir -p .postgres/libgcc
	@cd .postgres/libgcc && ar x $$($(C4_GCC) -print-libgcc-file-name)
	python3 -I $(PG)/c4/build.py --src $(PG) --work .postgres/gcc --compiler gcc --cc "$(PG_GCC_CC)" \
	    --jobs $(PG_JOBS) --steps compile
	@touch $@
.postgres/c4lc/.objs: $(PG_DEPS) $(C4LC_LISP) | $(LC32_BIN)
	python3 -I $(PG)/c4/build.py --src $(PG) --work .postgres/c4lc --compiler c4lc --cc "$(PG_C4LC_CC)" \
	    --jobs $(PG_C4LC_JOBS) --steps compile
	@touch $@
postgres-objs: .postgres/compiler .postgres/$(PG_COMPILER)/.objs
PORT_OBJS += postgres-objs
PHONY += postgres-objs
ifeq ($(PG_COMPILER),gcc)
# gcc's programs have no source maps yet: test-libjs's map check knows them
GCC_IMAGES += disk/c4ix-postgres.c4r $(foreach p,initdb pg_ctl psql pgbench createdb pg_isready pg_basebackup pg_regress,disk/c4ix-postgres-$(p).c4r)
endif

# test-postgres: c4/tests/test-postgres.sh (c4/README.md): the disk's own
# /usr/pgsql in 32-bit C4IX on c4pc-host -- initdb, a server, psql,
# regression batch A (21 tests) and a short pgbench
test-postgres: c4bb-images c4pc-host
	bash $(PG)/c4/tests/test-postgres.sh disk .postgres/test
PORT_TESTS += test-postgres
PHONY += test-postgres

# test-postgres-c4lc (check-full, plan-gccpkg): c4lc's build, linked against
# the images' libc and laid out apart (.postgres/c4lc/pgsql), put through the
# same from the test's disk, kept tested while gcc's is the disk's
.postgres/c4lc/.linked: .postgres/c4lc/.objs c4bb-images
	python3 -I $(PG)/c4/build.py --src $(PG) --work .postgres/c4lc --compiler c4lc --cc unused \
	    --rlink ./c4rlink32 --libc $(PG_LINKLIBC) --steps link --stage .postgres/c4lc/pgsql
	@touch $@
test-postgres-c4lc: .postgres/c4lc/.linked c4bb-images c4pc-host
	bash $(PG)/c4/tests/test-postgres.sh .postgres/c4lc/pgsql .postgres/test-c4lc
PHONY += test-postgres-c4lc
