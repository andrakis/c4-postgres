# PostgreSQL on C4IX

This repository is PostgreSQL 17.12 as postgresql.org releases it,
`postgresql-17.12.tar.bz2` (the branch `upstream`, its first commit, unchanged), with C4's port on
top on the branch `c4`. PostgreSQL is under the PostgreSQL Licence (`COPYRIGHT`).

C4IX is the Unix-like system of C4, a small virtual machine and the
operating systems around it. This port builds PostgreSQL's server, `initdb`, `pg_ctl`, `psql`,
`pgbench`, `pg_regress`, `pg_basebackup`, and src/bin/scripts's `createdb`, `createuser`, `dropdb`,
`dropuser`, `clusterdb`, `vacuumdb`, `reindexdb` and `pg_isready` for 32-bit C4IX, with gcc's C4
target by default (C4's plan-gccpkg): [andrakis/c4-gcc](https://github.com/andrakis/c4-gcc), branch `c4`, built by its
`c4/build.sh` as its `c4/README.md` explains, which C4's Makefile finds as `C4_GCC`
(`c4-elf-gcc`). `PG_COMPILER=c4lc` builds it with C4's own compiler c4lc instead, with no gcc.

## What is here

| path | what |
|---|---|
| `c4/config` | The headers PostgreSQL's `configure` wrote **inside C4IX** (`--with-template=linux --without-readline --without-zlib --without-icu --disable-spinlocks --disable-atomics`): `pg_config.h`, `pg_config_ext.h`, `ecpg_config.h`. |
| `c4/gen` | What PostgreSQL's build makes with perl, bison and flex: the parsers and scanners, the catalog headers, `fmgroids.h` and the rest. They come from a build of the same release on a Linux host, and do not depend on the word size. A C4 build needs none of those tools. `pg_config_paths.h` says `/usr/pgsql`, where C4IX's package puts it. |
| `c4/share` | What that build installs in `share`: the catalog (`postgres.bki`), the time zones `zic` compiled, the SQL scripts and the samples. |
| `c4/plan` | PostgreSQL's own build, replayed: `units.tsv` has each unit's directory, source and flags, and `links.json` the programs, archives and modules. `srclinks.txt` lists the links its `make` puts in the tree. In `units.tsv`, `VAL_CC`, `VAL_CFLAGS` and `VAL_LDFLAGS`, which `pg_config` reports, are filled in by the build. |
| `c4/build.py` | The build: the tree (the sources as links, with the above as copies), the units, and the programs, linked by C4's `c4rlink32` against C4IX's shared libc; `--stage DIR` lays out the install (`bin`, `share`, and in `lib` a file for each module folded into `postgres`); `--steps compile` or `link` does half. |
| `c4.mk` | This port's part of C4's Makefile: `make postgres-built` builds it against the images' libc and stages the package's `/usr/pgsql`, `make test-postgres` tests that, `make test-postgres-c4lc` the same built by c4lc (`PG_COMPILER=c4lc` packages that one). |
| `c4/disk-sources.txt` | What of this repository would go on C4IX's disk, should the port be put there: its licence and README, not the release's tree. |
| `c4/mkdltab.py` | The modules PostgreSQL loads with `dlopen` (plpgsql, the snowball dictionaries, the encoding conversions, ...) are linked into `postgres` itself. This writes their table for C4IX's libc (`__c4ix_dlregister`). |
| `c4/pqexp.c` | libpq's three exported encoding names: C4's programs link libpq and libpgcommon statically, where both copies would clash. |
| `c4/tests` | `test-postgres.sh`: an install's initdb, a server, `psql`, regression batch A (21 tests, from `src/test/regress`) and a short `pgbench` in 32-bit C4IX on C4's `c4pc-host`, and `pg-run.sh`, what C4IX runs. |

In C4IX it is a package, installed when asked for (`pkg install postgres`), and no part of the
disk or the CD: the server and its tools in `/usr/pgsql/bin`, its licence in `/usr/pgsql/COPYRIGHT`.

## Results (2026-12-30, gcc -Os)

All 1,073 units and the 15 programs build; `postgres` is 30.9 MB. In 32-bit C4IX, `initdb`, the
server, `psql` and all 21 tests of regression batch A pass, and `pgbench` runs with no failed
transactions.

## Not here yet

64-bit C4IX; the rest of the regression suite as C4's test; spinlocks on the VM's own CAS (gcc's
`__sync` builtins as opcodes).
