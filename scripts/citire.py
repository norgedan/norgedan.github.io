#!/usr/bin/env python3
"""citire.py — cititul unui capitol: foaia cititorilor si scorul lor (pas257, regulile 6 si 8).

  python3 -I -B citire.py --foaie DOC ANCORA[,ANCORA] FOLDER
        scrie in FOLDER: ro.txt, no.txt (textul capitolelor), fapte.txt (ce spune registrul nostru: afirmatiile
        documentului intreg si cele cu acelasi subiect, cu sursele lor, din pas260), intrebari.txt (intrebarile vii)
  python3 -I -B citire.py --inscrie Cnn DOC ANCORA[,ANCORA]     textul de acum al capitolelor e cel citit la Cnn (pas260);
        se ruleaza inainte de a pune greselile, pe paginile din care se face foaia
  python3 -I -B citire.py --scor       pe feluri de greseli: puse, gasite, ratate de toti; ce se pune data viitoare
  python3 -I -B citire.py --cititi     capitolele citite intreg de doi cititori masurati, DOC#ancora (pas274; garda, [18] si [19])
  python3 -I -B citire.py --verifica   ce ruleaza garda, [21]: OK / PROBLEMA / ATENTIE

Greselile puse dinadins le pune cine pregateste citirea, intr-o copie, din felurile scoase in fata de --scor.
Limite, spuse: masina nu stie daca greselile puse au fost grele sau usoare, nici daca cititorii au fost
independenti; cititorii de pana acum sunt acelasi model, deci pot rata toti acelasi lucru.
"""
import collections, hashlib, importlib.util, os, re, sys
sys.dont_write_bytecode = True
AICI = os.path.dirname(os.path.abspath(__file__))
s = importlib.util.spec_from_file_location('fisa', os.path.join(AICI, 'fisa.py'))
F = importlib.util.module_from_spec(s); s.loader.exec_module(F)
cale = lambda n: os.path.join(AICI, n)

def date():
    tip = [c[1] for c in F.tsv(cale('limba.tsv'), 4) if c[0] == 'tip']
    return tip, F.tsv(cale('intrebari.tsv'), 6), F.tsv(cale('citiri.tsv'), 7)

def pe_citire(ci):
    """{citire: (capitole, {cititor}, {greseala: (tip, gasita de cineva)})}"""
    r = collections.OrderedDict()
    for c in ci:
        x = r.setdefault(c[0], (set(), set(), {}))
        x[0].update(c[2].split()); x[1].add(c[3])
        x[2][c[4]] = (c[5], c[6] == 'da' or x[2].get(c[4], ('', False))[1])
    return r

def deschise():
    """{citire: capitolele oprite}: greseli adevarate inca neindreptate, din punctele deschise ale lui tinta.tsv (pas259).
    Doar cele Grave si Medii opresc (hotarat de Bogdan pe 26 dec. 2026, pas261): nuantele usoare se noteaza, altfel recitirea nu s-ar termina.
    pas264 (K7): „(citirea C08: corpus3-2#cap5 corpus3-2#cap7)” opreste doar capitolele numite; „(citirea C08)”, fara
    nume, le opreste pe toate, ca inainte ('*')."""
    r = collections.defaultdict(set)
    for c in F.tsv(cale('tinta.tsv'), 9):
        if c[3] not in ('FACUT', 'ACCEPTAT') and c[8] != 'Usor':
            for k, u in re.findall(r'citirea (C\d\d)(?::((?: [a-z0-9-]+#[\w-]+)+)\))?', c[1]):
                r[k].update(u.split() or ['*'])
    return r

TEXTE = {}
def suma(doc, anc):
    """Suma textului RO si NO al unui capitol, asa cum il primesc cititorii; '' daca nu mai exista."""
    if doc not in TEXTE:
        try:
            TEXTE[doc] = {c['anc']: hashlib.sha256('\n'.join([c['titlu'], c['titlu_no']] + [x[k] or '' for x in c['randuri'] for k in ('ro', 'no')]
                          + (c['no_altfel'] or [])).encode()).hexdigest()[:16] for c in F.aduna(doc, '')['capitole']}
        except F.Oprit:
            TEXTE[doc] = {}
    return TEXTE[doc].get(anc, '')

def citit_azi(c, loc):
    """Textul de azi al capitolului e cel pe care l-au primit cititorii la citirea c (pas260)."""
    return any(x[0] == c and x[1] == loc and x[2] == suma(*loc.split('#')) for x in F.tsv(cale('citiri-texte.tsv'), 3))

def cititi():
    """Capitolele care au o citire cu cel putin doi cititori, care impreuna au gasit tot ce s-a pus, si ale carei
    constatari sunt indreptate (pas259: scorul plin nu ajunge, daca greselile adevarate gasite sunt inca pe site);
    textul de azi e cel citit (pas260)."""
    desc = deschise()
    return {tuple(k.split('#')) for c, (cap, cit, gr) in pe_citire(date()[2]).items()
            if len(cit) >= 2 and gr and all(g for _, g in gr.values()) for k in cap if not desc.get(c, set()) & {'*', k} if citit_azi(c, k)}

def verifica():
    rau, slab = [], []
    tip, it, ci = date()
    if not tip or not it or not ci:
        return ['limba.tsv (grupul „tip”), intrebari.tsv sau citiri.tsv e gol — cititul nu se poate masura'], slab, ''
    ids = [c[0] for c in it]
    for i, c in enumerate(it):
        if not re.fullmatch(r'Q\d\d', c[0]) or c[0] in ids[:i]:
            rau.append(f'intrebari.tsv: id „{c[0]}” (Q01, o singura data)')
        if c[5] not in ('vie', 'scoasa') or not re.fullmatch(r'C\d\d', c[4]) or len(c[2].split()) < 4:
            rau.append(f'intrebari.tsv, „{c[0]}”: rand stricat (intrebarea, dupa = C01, stare = vie sau scoasa)')
    vii = collections.defaultdict(list)
    for c in it:
        if c[5] == 'vie':
            vii[c[1]].append(c)
    for t in tip:
        if not vii[t]:
            rau.append(f'felul de greseala „{t}” nu are nicio intrebare vie in intrebari.tsv')
    ide = F.tsv(cale('idei.tsv'), 3)
    if not ide:
        rau.append('idei.tsv e gol — proba intelesului nu are cu ce compara')
    for i, c in enumerate(ide):
        if not re.fullmatch(r'[a-z0-9-]+#[\w-]+', c[0]) or len(c[1].split()) < 8 or c[2] not in ('aprobat', 'propus') or c[0] in [x[0] for x in ide[:i]]:
            rau.append(f'idei.tsv, „{c[0]}”: rand stricat (doc#ancora o singura data, ideea de cel putin 8 cuvinte, aprobat sau propus)')
    for c in F.tsv(cale('citiri-texte.tsv'), 3):
        if c[0] not in {x[0] for x in ci} or not re.fullmatch(r'[a-z0-9-]+#[\w-]+', c[1]) or not re.fullmatch(r'[0-9a-f]{16}', c[2]):
            rau.append(f'citiri-texte.tsv, {c[0]} {c[1]}: rand stricat (o citire din citiri.tsv, doc#ancora, suma scrisa de --inscrie)')
    vazut, cate = set(), collections.defaultdict(collections.Counter)
    for c in ci:
        if (c[0], c[3], c[4]) in vazut or c[6] not in ('da', 'nu') or not re.fullmatch(r'C\d\d', c[0]):
            rau.append(f'citiri.tsv: {c[0]} {c[3]} {c[4]} — de doua ori sau stricat')
        vazut.add((c[0], c[3], c[4])); cate[c[0]][c[3]] += 1
    for k, x in cate.items():
        if len(set(x.values())) != 1:
            rau.append(f'citiri.tsv, {k}: cititorii nu au aceleasi greseli puse ({dict(x)}) — ce s-a ratat se scrie si el')
    pc = pe_citire(ci)
    for k, u in deschise().items():
        straine = sorted(u - {'*'} - (pc[k][0] if k in pc else set()))
        if straine:
            rau.append(f'tinta.tsv: un punct deschis spune „citirea {k}: {" ".join(straine)}”, dar citirea aceea nu are capitolul — nu ar opri nimic')
    for t in tip:
        dupa = max([c[4] for c in vii[t]], default='C00')
        ratat = [k for k, (_, _, g) in pc.items() if k > dupa and any(a == t and not b for a, b in g.values())]
        if len(ratat) >= 2:
            rau.append(f'felul „{t}” a fost ratat de toti cititorii in {" si ".join(ratat)}, dupa ultima lui intrebare ({dupa}) — cere o intrebare noua (regula 8)')
        pus = [b for _, _, g in pc.values() for a, b in g.values() if a == t]
        if len(pus) >= 5 and not any(pus):
            slab.append(f'felul „{t}”: pus de {len(pus)} ori, nevazut niciodata — intrebarea se propune la scos')
    n = sum(len(g) for _, _, g in pc.values()); d = sum(b for _, _, g in pc.values() for _, b in g.values())
    return rau, slab, f'cititul: {len([c for c in it if c[5] == "vie"])} intrebari vii, cate una cel putin pentru fiecare din cele {len(tip)} feluri de greseli; {len(pc)} citiri masurate, {d} din {n} greseli puse gasite de cel putin un cititor; {len(ide)} capitole cu ideea scrisa'

def scor():
    tip, it, ci = date(); pc = pe_citire(ci); r = []
    for t in tip:
        g = [b for _, _, x in pc.values() for a, b in x.values() if a == t]
        u = [c[6] == 'da' for c in ci if c[5] == t]
        r.append((sum(u) / len(u) if u else 0, t, len(g), sum(g), sum(u), len(u)))
    print('fel            puse  gasite de cineva  gasite, pe cititor')
    for p, t, n, d, a, b in sorted(r):
        print(f'{t:<14} {n:>4}  {d:>16}  {a} din {b}' + ('' if n else '   (nepus inca)'))
    print('de pus data viitoare, intai: ' + ', '.join(t for _, t, *_ in sorted(r)[:4]))
    print('citiri cu constatari grave sau medii inca deschise: ' + ('; '.join(f'{k} ({"tot" if "*" in u else " ".join(sorted(u))})' for k, u in sorted(deschise().items())) or 'niciuna'))
    print('capitole citite de doi, cu tot gasit: ' + (', '.join('#'.join(k) for k in sorted(cititi())) or 'niciunul'))

def inscrie(c, doc, anc):
    p = cale('citiri-texte.tsv')
    r = [x for x in F.tsv(p, 3) if not (x[0] == c and x[1] in [f'{doc}#{a}' for a in anc])]
    for a in anc:
        if not suma(doc, a):
            raise F.Oprit(f'{doc}: nu gasesc capitolul {a}')
        r.append([c, f'{doc}#{a}', suma(doc, a)])
    with open(p, encoding='utf-8') as h:
        ant = [l for l in h if l.startswith('#')]
    with open(p, 'w', encoding='utf-8') as h:
        h.write(''.join(ant) + ''.join('\t'.join(x) + '\n' for x in r))
    print(f'  {c}: textul de acum inscris pentru {" ".join(anc)}')

def foaie(doc, anc, unde):
    os.makedirs(unde, exist_ok=True)
    caps = [c for c in F.aduna(doc, '')['capitole']]
    lipsa = set(anc) - {c['anc'] for c in caps}
    if lipsa:
        raise F.Oprit(f'{doc}: nu gasesc capitolele {" ".join(sorted(lipsa))}')
    ro, no = [], []
    for c in caps:
        if c['anc'] in anc:
            ro += [f'=== {c["anc"]} ===', c['titlu']] + [x['ro'] for x in c['randuri']] + ['']
            no += [f'=== {c["anc"]} ===', c['titlu_no']] + (c['no_altfel'] if c['no_altfel'] is not None else [x['no'] for x in c['randuri'] if x['no']]) + ['']
    af = {c[0]: c for c in F.tsv(cale('afirmatii.tsv'), 8)}
    su = {c[0]: set([c[1]] + c[2].split()) - {'-'} for c in F.tsv(cale('afirmatii-subiecte.tsv'), 4)}
    ale = [x['marc'] for c in caps for x in c['randuri'] if x['marc']]
    aici = [x['marc'] for c in caps if c['anc'] in anc for x in c['randuri'] if x['marc']]
    teme = set().union(*[su.get(i, set()) for i in aici]) if aici else set()
    alese = list(dict.fromkeys(ale + [i for i in af if su.get(i, set()) & teme]))
    for n, t in (('ro.txt', ro), ('no.txt', no), ('fapte.txt', [f'{i} ({af[i][1]}): {af[i][3]}  | surse: {af[i][4]}' for i in alese if i in af]),
                 ('intrebari.txt', [f'{c[0]} [{c[1]}] {c[2]}' for c in date()[1] if c[5] == 'vie'])):
        with open(os.path.join(unde, n), 'w', encoding='utf-8') as h:
            h.write('\n'.join(t) + '\n')
        print(f'  scris: {os.path.join(unde, n)}  ({len(t)} randuri)')

def main(a):
    if a == ['--verifica']:
        rau, slab, bun = verifica()
        for l in rau:
            print('  PROBLEMA ' + l)
        for l in slab:
            print('  ATENTIE  ' + l)
        if not rau:
            print('  OK       ' + bun)
    elif a == ['--scor']:
        scor()
    elif a == ['--cititi']:
        for d, c in sorted(cititi()):
            print(f'{d}#{c}')
    elif len(a) == 4 and a[0] == '--inscrie' and re.fullmatch(r'C\d\d', a[1]):
        inscrie(a[1], a[2], a[3].split(','))
    elif len(a) == 4 and a[0] == '--foaie':
        foaie(a[1], a[2].split(','), a[3])
    else:
        print(__doc__); return 2
    return 0

if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1:]))
    except F.Oprit as e:
        print(f'citire.py: {e}', file=sys.stderr); sys.exit(2)
