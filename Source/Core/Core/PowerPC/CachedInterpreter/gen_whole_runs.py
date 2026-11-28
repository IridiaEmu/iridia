#!/usr/bin/env python3
"""GameCube/Wii whole runs: one generated handler per common run of micro-ops, guest GPRs held in locals.

A shape is a run of micro-ops (or a piece of one, at most --chunk long) keyed by the op codes plus the pattern of
register reuse (registers numbered by first use, Z = the rA|0 literal zero). Register numbers and immediates are
read from the run's payloads, so one handler serves every run with that key. A local is loaded when the run first
reads it and written back once at the end; a memory op that misses the direct path flushes, takes the slow path,
and reloads what it wrote.

Usage: gen_whole_runs.py --keys WholeRunShapes.txt out.inc                (build step)
       gen_whole_runs.py N out.inc [--chunk L] game1.shapes [...]         (picks the top N, prints coverage)
       gen_whole_runs.py --sweep game1.shapes [...]                       (coverage table only)
"""
import sys
from collections import defaultdict

NAMES = ('CONST32 CONST32_ADDRA ADDI ADDIS ORI ORIS XORI XORIS ANDI ANDIS RLWINM_IMM AND_RR OR_RR XOR_RR RLWIMI_IMM '
         'RLWNM_VAR ANDC_RR ORC_RR NAND_RR NOR_RR EQV_RR CNTLZW EXTSB EXTSH SLW_VAR SRW_VAR SRAW_VAR SRAWI_IMM ADD_RR '
         'ADDC_RR ADDE_RR ADDME ADDZE SUBF_RR SUBFC_RR SUBFE_RR SUBFME SUBFZE CMP_S_RR CMPL_U_RR CMP_S_IMM CMPL_U_IMM '
         'MULLI SUBFIC ADDIC NEG MULLW MULHW MULHWU DIVW DIVWU MFSPR_RAW MTSPR_RAW ADD_IMM32 CONST_SPR MEM_LWZ MEM_LBZ '
         'MEM_LHZ MEM_LHA MEM_STW MEM_STB MEM_STH MEM_LWZX MEM_LBZX MEM_LHZX MEM_LHAX MEM_STWX MEM_STBX MEM_STHX '
         'MEM_LWZU MEM_LBZU MEM_LHZU MEM_LHAU MEM_STWU MEM_STBU MEM_STHU MEM_LWZUX MEM_LBZUX MEM_LHZUX MEM_LHAUX '
         'MEM_STWUX MEM_STBUX MEM_STHUX NOP').split()
OP = {n: i for i, n in enumerate(NAMES)}

# Roles of (rd, ra, rb): W write, R read, U read+write, Z read with r0 meaning zero, - not a GPR.
ROLE = {}
for n in NAMES:
    ROLE[n] = 'WR-'
for n in ('CONST32', 'MFSPR_RAW'):
    ROLE[n] = 'W--'
for n in ('ADDI', 'ADDIS'):
    ROLE[n] = 'WZ-'
for n in ('AND_RR OR_RR XOR_RR RLWNM_VAR ANDC_RR ORC_RR NAND_RR NOR_RR EQV_RR SLW_VAR SRW_VAR SRAW_VAR ADD_RR '
          'ADDC_RR ADDE_RR SUBF_RR SUBFC_RR SUBFE_RR MULLW MULHW MULHWU DIVW DIVWU').split():
    ROLE[n] = 'WRR'
ROLE['RLWIMI_IMM'] = 'UR-'
for n in ('CMP_S_RR', 'CMPL_U_RR'):
    ROLE[n] = '-RR'
for n in ('CMP_S_IMM', 'CMPL_U_IMM'):
    ROLE[n] = '-R-'
ROLE['MTSPR_RAW'] = 'R--'
for n in ('CONST_SPR', 'NOP'):
    ROLE[n] = '---'
MEMK = {'LWZ': 'LWZ', 'LBZ': 'LBZ', 'LHZ': 'LHZ', 'LHA': 'LHA', 'STW': 'STW', 'STB': 'STB', 'STH': 'STH'}
for n in NAMES:
    if not n.startswith('MEM_'):
        continue
    k = n[4:7]
    form = n[7:]
    load = k[0] == 'L'
    d = 'W' if load else 'R'
    a = 'U' if 'U' in form else 'R'
    b = 'R' if 'X' in form else '-'
    ROLE[n] = d + a + b
CMPS = {'CMP_S_RR', 'CMPL_U_RR', 'CMP_S_IMM', 'CMPL_U_IMM'}
FIELDS = ('rd', 'ra', 'rb')


def parse_line(line):
    p = line.split()
    if not p:
        return None
    ops = []
    for t in p[1:]:
        o, regs = t.split(':')
        ops.append((NAMES[int(o)], tuple(int(x) for x in regs.split('.'))))
    return int(p[0]), ops


def key_of(ops):
    slots, parts = {}, []
    for name, regs in ops:
        s = []
        for role, r in zip(ROLE[name], regs):
            if role == '-':
                continue
            if role == 'Z' and r == 0:
                s.append('Z')
                continue
            if r not in slots:
                slots[r] = len(slots)
            s.append(str(slots[r]))
        parts.append(name + ':' + ','.join(s))
    return ' '.join(parts)


def pieces(ops, chunk):
    """The parts of an emitted run that get a handler: a trailing compare stays alone (it fuses with its branch)."""
    if ops and ops[-1][0] in CMPS:
        ops = ops[:-1]
    out = []
    for i in range(0, len(ops), chunk):
        p = ops[i:i + chunk]
        if len(p) >= 2:
            out.append(p)
    return out


class Gen:
    def __init__(self, key):
        self.key = key
        self.lines = []
        self.loaded = set()
        self.dirty = set()
        self.where = {}

    def L(self, s):
        self.lines.append(s)

    def rd(self, slot):
        if slot == 'Z':
            return '0u'
        if slot not in self.loaded:
            self.L(f'g{slot} = ppc_state.gpr[{self.where[slot]}];')
            self.loaded.add(slot)
        return f'g{slot}'

    def wr(self, slot, expr):
        self.L(f'g{slot} = {expr};')
        self.loaded.add(slot)
        self.dirty.add(slot)

    def flush(self, slots):
        for s in sorted(slots, key=int):
            if s in self.dirty:
                self.L(f'ppc_state.gpr[{self.where[s]}] = g{s};')

    def reload(self, slot):
        self.L(f'g{slot} = ppc_state.gpr[{self.where[slot]}];')
        self.loaded.add(slot)

    def step(self, k, name, slots):
        E = f'e[{k}]'
        roles = [r for r in ROLE[name] if r != '-']
        flds = [f for f, r in zip(FIELDS, ROLE[name]) if r != '-']
        o = dict(zip(flds, slots))
        for f, s in o.items():
            if s != 'Z':
                self.where.setdefault(s, f'{E}.{f}')
        R = lambda f: self.rd(o[f])
        W = lambda f, x: self.wr(o[f], x)
        cr0 = lambda v: self.L(f'if ({E}.rc) CI_UpdateCR0(ppc_state, {v});')
        simm = f'u32(s32(s16({E}.imm & 0xFFFF)))'
        if name == 'CONST32':
            W('rd', f'{E}.imm')
        elif name == 'ADD_IMM32':
            W('rd', f'{R("ra")} + {E}.imm')
        elif name == 'ADDI':
            W('rd', f'{R("ra")} + {simm}')
        elif name == 'ADDIS':
            W('rd', f'{R("ra")} + ({simm} << 16)')
        elif name in ('ORI', 'XORI', 'ORIS', 'XORIS'):
            op = '|' if name[0] == 'O' else '^'
            sh = ' << 16' if name.endswith('S') else ''
            W('rd', f'{R("ra")} {op} ((({E}.imm & 0xFFFFu)){sh})')
        elif name == 'RLWINM_IMM':
            W('rd', f'std::rotl({R("ra")}, {E}.rb) & {E}.imm')
            cr0(self.rd(o['rd']))
        elif name in ('OR_RR', 'AND_RR', 'XOR_RR', 'ANDC_RR'):
            op = {'OR_RR': '|', 'AND_RR': '&', 'XOR_RR': '^', 'ANDC_RR': '& ~'}[name]
            a, b = R('ra'), R('rb')
            W('rd', f'{a} {op}{b}' if op == '& ~' else f'{a} {op} {b}')
            cr0(self.rd(o['rd']))
        elif name == 'RLWIMI_IMM':
            d, a = R('rd'), R('ra')
            W('rd', f'({d} & ~{E}.imm) | (std::rotl({a}, {E}.rb) & {E}.imm)')
            cr0(self.rd(o['rd']))
        elif name in ('EXTSB', 'EXTSH'):
            t = 's8' if name == 'EXTSB' else 's16'
            W('rd', f'u32(s32({t}({R("ra")})))')
            cr0(self.rd(o['rd']))
        elif name == 'ADD_RR':
            self.L('{')
            a, b = R('ra'), R('rb')
            self.L(f'const u32 a = {a}, b = {b}, r = a + b;')
            W('rd', 'r')
            self.L(f'if ({E}.imm & 1u) ppc_state.SetXER_OV(CI_HasAddOverflowed(a, b, r));')
            cr0('r')
            self.L('}')
        elif name == 'SUBF_RR':
            self.L('{')
            a, b = R('ra'), R('rb')
            self.L(f'const u32 a = ~{a}, b = {b}, r = a + b + 1u;')
            W('rd', 'r')
            self.L(f'if ({E}.imm & 1u) ppc_state.SetXER_OV(CI_HasAddOverflowed(a, b, r));')
            cr0('r')
            self.L('}')
        elif name in ('CMP_S_IMM', 'CMPL_U_IMM', 'CMP_S_RR', 'CMPL_U_RR'):
            signed = name.startswith('CMP_S')
            a = R('ra')
            if name.endswith('IMM'):
                b = f's32(s16({E}.imm & 0xFFFF))' if signed else f'({E}.imm & 0xFFFFu)'
            else:
                b = R('rb')
            t = 's32' if signed else 'u32'
            self.L(f'{{ const {t} a = {t}({a}), b = {t}({b}); CI_WriteCompare(ppc_state, {E}.rd, a < b, a > b); }}')
        elif name == 'MFSPR_RAW':
            W('rd', f'ppc_state.spr[{E}.imm]')
        elif name == 'MTSPR_RAW':
            self.L(f'ppc_state.spr[{E}.imm] = {R("rd")};')
        elif name == 'CONST_SPR':
            self.L(f'ppc_state.spr[{E}.rd] = {E}.imm;')
        elif name == 'NOP':
            pass
        elif name.startswith('MEM_'):
            kind = name[4:7]
            form = name[7:]
            upd, idx = 'U' in form, 'X' in form
            load = kind[0] == 'L'
            a = R('ra')
            off = R('rb') if idx else f'u32(s32(s16({E}.imm)))'
            self.L('{')
            self.L(f'const u32 ea = {a} + {off};')
            reads = {o['ra']} | ({o['rb']} if idx else set()) | (set() if load else {o['rd']})
            pre = reads & self.dirty
            if load:
                self.L(f'u32 v; if (CI_WbLoad<CIMemKind::{kind}>(ppc_state, ea, v)) [[likely]] {{')
                self.wr(o['rd'], 'v')
                if upd:
                    self.wr(o['ra'], 'ea')
            else:
                v = R('rd')
                self.L(f'if (CI_WbStore<CIMemKind::{kind}>(ppc_state, ea, {v})) [[likely]] {{')
                if upd:
                    self.wr(o['ra'], 'ea')
            self.L('} else {')
            for x in sorted(pre, key=int):
                self.L(f'ppc_state.gpr[{self.where[x]}] = g{x};')
            self.L(f'CI_SlowMem<CIMemKind::{kind}, {str(idx).lower()}, {str(upd).lower()}>(ppc_state, {E});')
            if load:
                self.reload(o['rd'])
            if upd:
                self.reload(o['ra'])
            self.L('}')
            self.L('}')
        else:
            # Anything else runs its own handler on the guest state.
            mine = [s for s in slots if s != 'Z']
            self.flush(set(mine))
            self.L(f'{name}<false>(ppc_state, &{E});')
            for f, s in o.items():
                if ROLE[name][FIELDS.index(f)] in 'WU':
                    self.reload(s)

    def build(self, fname):
        parts = self.key.split(' ')
        for k, p in enumerate(parts):
            name, s = p.split(':')
            self.step(k, name, s.split(',') if s else [])
        self.flush(self.dirty)
        n = len(parts)
        used = sorted(self.loaded, key=int)
        decl = ('u32 ' + ', '.join(f'g{s}' for s in used) + ';') if used else ''
        body = '\n    '.join(([decl] if decl else []) + self.lines)
        return (f'  template <bool chain>\n  static s32 {fname}(PowerPC::PowerPCState& ppc_state, const void* payload)\n'
                f'  {{\n    const MicroOpPayload* e = static_cast<const MicroOpPayload*>(payload);\n    {body}\n'
                f'    CI_CHAIN_EXIT(chain, payload, {n} * sizeof(MicroOpPayload));\n  }}\n')


def load(files, chunk):
    games = []
    for f in files:
        per, total = defaultdict(int), 0
        for line in open(f):
            r = parse_line(line)
            if not r:
                continue
            w, ops = r
            total += w * len(ops)
            for p in pieces(ops, chunk):
                per[key_of(p)] += w * len(p)
        games.append((f, per, total))
    return games


def top_keys(games, n):
    score = defaultdict(float)
    for f, per, total in games:
        for k, v in per.items():
            score[k] += v / total / len(games)
    return [k for k, _ in sorted(score.items(), key=lambda kv: -kv[1])[:n]]


def coverage(games, chosen):
    return [100 * sum(v for k, v in per.items() if k in chosen) / total for f, per, total in games]


def write(out, top, chunk):
    with open(out, 'w') as o:
        o.write('// Generated by gen_whole_runs.py from WholeRunShapes.txt.\n')
        o.write('#if defined(CI_WHOLE_RUN_HANDLERS)\n')
        for i, key in enumerate(top):
            o.write(Gen(key).build(f'WholeRun{i}'))
        o.write('#elif defined(CI_WHOLE_RUN_TABLE)\n')
        o.write('static const WholeRunShape kWholeRunShapes[] = {\n')
        for i, key in enumerate(top):
            o.write(f'    {{"{key}", &MicroOpHandlers::WholeRun{i}<false>, &MicroOpHandlers::WholeRun{i}<true>}},\n')
        o.write('};\n#else\n')
        o.write(f'static constexpr u32 kWholeRunChunk = {chunk};\n')
        o.write('static constexpr const char kWholeRunRoles[][4] = {' +
                ', '.join(f'"{ROLE[x]}"' for x in NAMES) + '};\n')
        o.write('static constexpr const char* kWholeRunNames[] = {' +
                ', '.join(f'"{x}"' for x in NAMES) + '};\n')
        o.write('#endif\n')


def main():
    a = sys.argv[1:]
    if a[0] == '--keys':
        top = [line.rstrip('\n') for line in open(a[1]) if line.strip()]
        write(a[2], top, 20)
        return
    if a[0] == '--sweep':
        files = a[1:]
        for chunk in (4, 6, 8, 12, 20):
            g = load(files, chunk)
            row = []
            for n in (250, 500, 1000, 2000, 4000, 8000):
                c = coverage(g, set(top_keys(g, n)))
                row.append(f'{n}: ' + '/'.join(f'{x:.1f}' for x in c))
            print(f'chunk {chunk:2d}  ' + '  '.join(row))
        return
    n, out = int(a[0]), a[1]
    a = a[2:]
    chunk = 20
    if a[0] == '--chunk':
        chunk = int(a[1])
        a = a[2:]
    g = load(a, chunk)
    top = top_keys(g, n)
    write(out, top, chunk)
    for (f, per, total), c in zip(g, coverage(g, set(top))):
        print(f'{f}: {len(top)} shapes, chunk {chunk}, cover {c:.1f}% of executed micro-ops')


if __name__ == '__main__':
    main()
