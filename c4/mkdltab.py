#!/usr/bin/env python3
# mkdltab.py TREE PLAN OUT.c -- the modules PostgreSQL loads with dlopen (plpgsql, the
# snowball dictionaries, the encoding conversions...), which C4's build links into postgres
# itself, as a table for C4IX's libc (dlfcn.h, __c4ix_dlregister): each module, with what
# PostgreSQL asks dlsym for in it -- Pg_magic_func, _PG_init, the _PG_*_init hooks, and every
# PG_FUNCTION_INFO_V1 function and its pg_finfo_. A module's Pg_magic_func and _PG_init are
# compiled as Pg_magic_func_NAME and _PG_init_NAME (c4/plan/units.tsv's -D), so that one
# program can hold them all. Registered from a constructor.
import json, os, re, sys
tree, plan, out = sys.argv[1], sys.argv[2], sys.argv[3]
units = {}
for line in open(os.path.join(plan, 'units.tsv')):
    f = line.rstrip('\n').split('\t')
    units[f[0]] = os.path.join(tree, f[1], f[2])
mods = json.load(open(os.path.join(plan, 'links.json')))['plan']['src/backend/postgres']['modules']
decl, tabs, ents = [], [], []
for m in sorted(mods):
    syms = []
    for o in mods[m]['objs']:
        s = open(units[o], errors='replace').read()
        if 'PG_MODULE_MAGIC' in s:
            syms.append(('Pg_magic_func', 'Pg_magic_func_' + m))
        if re.search(r'^_PG_init\s*\(\s*void\s*\)', s, re.M):
            syms.append(('_PG_init', '_PG_init_' + m))
        for h in re.findall(r'^(_PG_\w+_init)\s*\(', s, re.M):
            syms.append((h, h))
        for fn in re.findall(r'PG_FUNCTION_INFO_V1\(\s*(\w+)\s*\)', s):
            syms.append((fn, fn))
            syms.append(('pg_finfo_' + fn, 'pg_finfo_' + fn))
    seen, rows = set(), []
    for n, c in syms:
        if n in seen:
            continue
        seen.add(n)
        rows.append((n, c))
        decl.append('extern int %s();' % c)
    tabs.append('static struct __c4ix_dlsym s_%s[] = {\n%s\n  { 0, 0 } };'
                % (m, '\n'.join('  { "%s", (void *) %s },' % r for r in rows)))
    ents.append('  { "%s", s_%s },' % (m, m))
open(out, 'w').write('#include <dlfcn.h>\n' + '\n'.join(sorted(set(decl))) + '\n' + '\n'.join(tabs)
                     + '\nstatic struct __c4ix_dlmod c4dl_mods[] = {\n' + '\n'.join(ents) + '\n  { 0, 0 } };\n'
                     + 'static void __attribute__((constructor)) c4dl_register(void) { __c4ix_dlregister(c4dl_mods); }\n')
print('dltab: %d modules, %d symbols' % (len(ents), len(set(decl))))
