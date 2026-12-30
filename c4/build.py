#!/usr/bin/env python3
# build.py -- PostgreSQL for 32-bit C4IX (c4's plan-gccpkg, section 8): the units, archives and
# programs of PostgreSQL's own build (c4/plan: units.tsv, links.json, a replay of a host build
# with the switches C4IX's configure chose), compiled by gcc's C4 target or by c4lc and linked
# by c4rlink32 against C4IX's shared libc. Run from c4's root by ports/postgres/c4.mk:
#
#   python3 -I ports/postgres/c4/build.py --src ports/postgres --work .postgres/gcc \
#       --compiler gcc --cc "c4-elf-gcc -Os ..." --rlink ./c4rlink32 --libc LIBC.c4s \
#       [--libgcc DIR] [--jobs N] [--stage DIR] [--steps all|compile|link]
#
# --steps: all (the default); compile, the tree and the units alone, which need no libc (c4's
# c4bb-images builds them before it has made the libc: PORT_OBJS); link, the programs and the
# stage from those objects (c4-images.sh, against the images' libc).
#
# The tree it compiles is WORK/src: PostgreSQL's sources as links, with C4IX's configure
# headers (c4/config), the files a build generates with perl, bison and flex (c4/gen, the
# host build's; they do not depend on the word size) and configure's links put in as copies.
# Objects go to WORK/obj, programs to WORK/bin (NAME.c4r); --stage lays out the install
# (below). Prints one line a failure and a summary; exits non-zero if a unit or a link fails.
import argparse, concurrent.futures, json, os, shlex, shutil, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument('--src', required=True)
ap.add_argument('--work', required=True)
ap.add_argument('--compiler', choices=('gcc', 'c4lc'), required=True)
ap.add_argument('--cc', required=True)
ap.add_argument('--rlink', default='')
ap.add_argument('--libc', default='')
ap.add_argument('--libgcc', default='')
ap.add_argument('--jobs', type=int, default=os.cpu_count() or 2)
ap.add_argument('--stage', default='')
ap.add_argument('--steps', choices=('all', 'compile', 'link'), default='all')
a = ap.parse_args()
COMPILE = a.steps in ('all', 'compile')
LINK = a.steps in ('all', 'link')
if LINK and not (a.libc and a.rlink):
    ap.error('--libc and --rlink are needed to link')

SRC = os.path.abspath(a.src)
W = os.path.abspath(a.work)
C4 = os.path.join(SRC, 'c4')
T = os.path.join(W, 'src')
O = os.path.join(W, 'obj')
B = os.path.join(W, 'bin')
CC = shlex.split(a.cc)

# ---- the tree --------------------------------------------------------------------------
# configure's links (C4IX's config.status: CONFIG_LINKS), and the links PostgreSQL's make
# puts in the tree (c4/plan/srclinks.txt: initdb's localtime.c, the backend's generated
# headers in src/include, ...), as copies
LINKS = {'src/include/pg_config_os.h': 'src/include/port/linux.h',
         'src/backend/port/pg_sema.c': 'src/backend/port/posix_sema.c',
         'src/backend/port/pg_shmem.c': 'src/backend/port/sysv_shmem.c'}
for line in open(os.path.join(C4, 'plan', 'srclinks.txt')):
    if line.strip():
        dst, frm = line.rstrip('\n').split('\t')
        LINKS[dst] = frm

def put(rel, frm):
    dst = os.path.join(T, rel)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if os.path.lexists(dst):
        os.remove(dst)
    shutil.copyfile(frm, dst)

def make_tree():
    shutil.rmtree(T, ignore_errors=True)
    for root, dirs, files in os.walk(SRC):
        rel = os.path.relpath(root, SRC)
        if rel == '.':
            dirs[:] = [d for d in dirs if d not in ('.git', 'c4')]
        os.makedirs(os.path.join(T, rel), exist_ok=True)
        for f in files:
            if rel == '.' and f in ('c4.mk', 'c4-images.sh', 'c4ix.vfs.txt'):
                continue
            os.symlink(os.path.join(root, f), os.path.join(T, rel, f))
    for top in ('gen', 'config'):
        base = os.path.join(C4, top)
        for root, _, files in os.walk(base):
            for f in files:
                put(os.path.relpath(os.path.join(root, f), base), os.path.join(root, f))
    for dst, frm in LINKS.items():
        put(dst, os.path.join(T, frm))
    # version()'s "compiled by": C4IX's configure ran with CC=c99; this build's compiler
    pc = os.path.join(T, 'src/include/pg_config.h')
    s = open(pc).read().replace('compiled by c99,', 'compiled by %s,' % {'gcc': 'gcc (c4-elf)', 'c4lc': 'c4lc'}[a.compiler])
    open(pc, 'w').write(s)

# ---- the units ---------------------------------------------------------------------------
# pg_config's report of the build (src/common/config_info.c's VAL_*): this one's
VALS = {'@VAL_CC@': {'gcc': 'c4-elf-gcc', 'c4lc': 'c4lc'}[a.compiler],
        '@VAL_CFLAGS@': ' '.join(CC[1:]),
        '@VAL_LDFLAGS@': ''}

def obj(o):
    return os.path.join(O, o[:-2] + '.c4o')

def compile_one(row):
    out, d, s, flags = row[0], row[1], row[2], row[3:]
    flags = [f.replace('@VAL_CC@', VALS['@VAL_CC@']).replace('@VAL_CFLAGS@', VALS['@VAL_CFLAGS@'])
             .replace('@VAL_LDFLAGS@', VALS['@VAL_LDFLAGS@']) for f in flags]
    o = obj(out)
    os.makedirs(os.path.dirname(o), exist_ok=True)
    if a.compiler == 'gcc':
        cmd = CC + flags + ['-c', s, '-o', o]
    else:
        cmd = CC + flags + [s, o]
    r = subprocess.run(cmd, cwd=os.path.join(T, d), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if r.returncode != 0 or not os.path.exists(o):
        first = next((l for l in r.stdout.splitlines() if 'error' in l or 'rror:' in l), r.stdout.strip()[-200:])
        return out, first
    return out, None

rows = [l.rstrip('\n').split('\t') for l in open(os.path.join(C4, 'plan', 'units.tsv')) if l.strip()]
bad = []
if COMPILE:
    make_tree()
    # libpq's three exported encoding names, and the modules folded into postgres
    extra = [['c4/pqexp.o', '.', os.path.join(C4, 'pqexp.c'), '-I', 'src/include']]
    subprocess.run([sys.executable, '-I', os.path.join(C4, 'mkdltab.py'), T, os.path.join(C4, 'plan'),
                    os.path.join(T, 'c4dltab.c')], check=True, stdout=subprocess.DEVNULL)
    extra.append(['c4/dltab.o', '.', 'c4dltab.c', '-I', 'src/include'])
    shutil.rmtree(O, ignore_errors=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as ex:
        for out, err in ex.map(compile_one, rows + extra):
            if err:
                bad.append(out)
                print('FAIL %s :: %s' % (out, err))
    print('postgres: %d units, %d failed (%s)' % (len(rows) + len(extra), len(bad), a.compiler))

# ---- the programs ----------------------------------------------------------------------------
J = json.load(open(os.path.join(C4, 'plan', 'links.json')))
if not LINK:
    sys.exit(1 if bad else 0)
lg = sorted(os.path.join(a.libgcc, f) for f in os.listdir(a.libgcc) if f.endswith('.o')) if a.libgcc else []
os.makedirs(B, exist_ok=True)
lbad = []
for prog, v in sorted(J['plan'].items()):
    objs = [obj(o) for o in v['objs']]
    if prog == 'src/backend/postgres':
        for m in sorted(v.get('modules', {})):
            objs += [obj(o) for o in v['modules'][m]['objs']]
        objs.append(obj('c4/dltab.o'))
    elif 'src/interfaces/libpq/libpq.a' in v['archives']:
        objs.append(obj('c4/pqexp.o'))
    mem = []
    for ar in v['archives']:
        mem += [obj(o) for o in J['archives'][ar]]
    name = os.path.basename(prog)
    out = os.path.join(B, name + '.c4r')
    cmd = [a.rlink] + objs + ['-l', a.libc, '--start-lib'] + mem + lg + ['-o', out]
    r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if r.returncode != 0:
        lbad.append(name)
        print('LINK FAIL %s :: %s' % (name, ' | '.join(r.stdout.splitlines()[:4])))
print('postgres: %d programs, %d failed' % (len(J['plan']), len(lbad)))

# ---- the install ------------------------------------------------------------------------------
# --stage DIR: what C4IX's /usr/pgsql holds (pg_config_paths.h; PostgreSQL finds share and lib
# beside bin, wherever bin is): COPYRIGHT, the licence's notice, which a copy must carry; bin,
# the programs; share, the host build's install of it
# (c4/share: postgres.bki, the time zones zic compiled, the SQL and samples); lib, a file for
# each module postgres has folded in, as its loader looks for MODULE.so before it asks for it
# (C4IX's dlopen answers from postgres's own table, c4/mkdltab.py)
if a.stage and not bad and not lbad:
    D = os.path.abspath(a.stage)
    shutil.rmtree(D, ignore_errors=True)
    os.makedirs(os.path.join(D, 'bin'))
    for prog in sorted(J['plan']):
        name = os.path.basename(prog)
        shutil.copyfile(os.path.join(B, name + '.c4r'), os.path.join(D, 'bin', name))
        os.chmod(os.path.join(D, 'bin', name), 0o755)
    shutil.copyfile(os.path.join(SRC, 'COPYRIGHT'), os.path.join(D, 'COPYRIGHT'))
    shutil.copytree(os.path.join(C4, 'share'), os.path.join(D, 'share'))
    os.makedirs(os.path.join(D, 'lib'))
    for m in sorted(J['plan']['src/backend/postgres'].get('modules', {})):
        open(os.path.join(D, 'lib', os.path.basename(m) + '.so'), 'w').close()
    print('postgres: staged in %s' % a.stage)
sys.exit(1 if bad or lbad else 0)
