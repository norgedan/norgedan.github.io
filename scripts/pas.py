#!/usr/bin/env python3
"""pas.py (pas269; P14-P16, P18) — fisa pasului si structura care se pazeste pe ea insasi.

Capul unghiului (regulile 7 si 8): cautam raul inainte sa creasca si ne verificam la inceput si la sfarsit,
pasul mic fata de tabloul mare.  Fisa sta in pasi.tsv:

  python3 -I -B pas.py --tablou                                  unde suntem, din registre, cu termenele din 30 de zile (nu scrie nimic)
  python3 -I -B pas.py --inceput pasNNN "PUNCTE" "TINTE" "DE CE" deschide fisa: punctele din tinta.tsv pe care le
                                                                rezolva, tinte masurabile („nehotarate<5220”), motivul ordinii
  python3 -I -B pas.py --sfarsit pasNNN "CE A IESIT" "RAUL"      o inchide: masoara din nou; raul gasit = id-uri care
                                                                exista (C.., I.., E..) sau „niciunul: ce s-a cautat”
  python3 -I -B pas.py --verifica                                garda [25]

--verifica cere:  fisa ultimului pas inchisa, cu cifrele ei egale cu cele masurate acum si tintele atinse (sau
„NEATINS: de ce”); contextul si ghidul, neschimbate de la inchidere; niciun punct, lectie, intrebare, test sau fisa
disparuta fata de ultimul commit si de ce e publicat, afara de cele din iesite.tsv, cu motiv; un punct FACUT cu
„proba: ”; o lectie cu proba care exista; un test cu mesaj propriu; fiecare cititor, cu modelul lui.
Limita: masina vede daca fisa e completa si cifrele adevarate, nu daca omul sau Claude a gandit bine.
"""
import collections, importlib.util, os, re, subprocess, sys, time, zlib

AICI = os.path.dirname(os.path.abspath(__file__)); HUB = os.path.dirname(AICI)
DE_LA = 269                                   # primul pas cu fisa
VECHI = '1344067126-7887'   # amprenta lui reguli-vechi.tsv: unde a mers fiecare din cele 86; se schimba doar cu cifra asta, sub sigiliu
DOC = ('context-sesiune.html', 'ghid-github-norgedan.html')
FARA_PROBA = 25                               # lectii „OM” pe care nu le verifica nimic, nici o intrebare; scade, nu creste
# punctele FACUT inainte de regula probei (pas269); nota lor numeste pasul
FACUTE = set((
    'A2 A3 A4 A5 A7 A8 A9 A12 A14 B4 B6 B7 B9 B13 B14 B15 B16 B20 B24 B25 B29 V1 V2 V5 V6 V7 V10 V11 C2 C20 C50 C51 '
    'C52 C55 C57 C60 C61 C68 C69 C72 C73 C74 C81 C96 C99 C100 C104 C105 C106 C107 C108 C109 C110 C111 ').split())
GENERIC = re.compile(r'^\W*(PROBLEMA|ATENTIE|OK|REZULTAT|NU face push|probleme?|ok|NU)\W*$')


class Oprit(Exception):
    pass


def text(f):
    with open(os.path.join(AICI, f), encoding='utf-8') as h:
        return h.read()


def randuri(t, n=None, f=''):
    r = [l.split('\t') for l in t.split('\n') if l.strip() and not l.startswith('#')]
    for c in r:
        if n and len(c) != n:
            raise Oprit(f'{f}, „{c[0]}”: {len(c)} coloane in loc de {n}')
        if '' in c:
            raise Oprit(f'{f}, „{c[0]}”: o coloana goala (pune -)')
    return r


def reg(f, n=None, gol=False):
    r = randuri(text(f), n, f)
    if not r and not gol:
        raise Oprit(f'{f}: niciun rand citit')
    return r


def suma(f):
    b = re.sub(rb'\s+', b' ', open(os.path.join(HUB, f), 'rb').read())
    return f'{zlib.crc32(b)}-{len(b)}'


def tablou():
    """Tabloul mare, masurat din registre."""
    t = collections.OrderedDict()
    st = re.search(r'(\d+) verificate rând cu rând, \d+ după metoda veche, \d+ neverificate', re.sub(r'<[^>]+>', '', open(os.path.join(HUB, 'status-proiect.html'), encoding='utf-8').read()))
    if not st:
        raise Oprit('status-proiect.html: starea socotita a capitolelor nu se gaseste')
    t['verificate'] = int(st[1])
    neh = tot = 0
    d = os.path.join(AICI, 'randuri')
    for f in sorted(x for x in os.listdir(d) if x.endswith('.tsv')):
        for c in randuri(open(os.path.join(d, f), encoding='utf-8').read()):
            tot += 1; neh += not re.match(r'pas\d+[a-z]?:', c[5])
    if not tot:
        raise Oprit('randuri/: niciun rand citit')
    t['nehotarate'] = neh
    p = [c for c in reg('tinta.tsv', 9) if c[3] in ('DE_FACUT', 'DESCHIS')]
    t['deschise'] = len(p); t['grave'] = sum(c[8] == 'Grav' for c in p)
    t['unite'] = sum(c[3] == 'UNIT' for c in reg('tinta.tsv', 9))   # pas270: munca adevarata; „deschise” scade si doar prin unire
    t['incidente'] = sum(c[9] == 'DESCHIS' for c in reg('incidente.tsv', 10))
    cau = {c[0] for c in reg('cautari.tsv', 5, True)}
    t['necautate'] = sum(c[7] != '-' and c[0] not in cau for c in reg('afirmatii.tsv', 8))
    t['fara_proba'] = sum(c[1] == 'OM' and c[2] == '-' for c in reg('lectii.tsv', 5))
    return t


def scris(t):
    return ' '.join(f'{k}={v}' for k, v in t.items())


def citit(s):
    if not re.fullmatch(r'[a-z_]+=\d+( [a-z_]+=\d+)*', s):
        raise Oprit(f'pasi.tsv: tablou stricat: „{s[:60]}”')
    return {k: int(v) for k, v in (x.split('=') for x in s.split())}


def documente():
    return ' '.join(suma(f) for f in DOC)


def nr(p):
    m = re.fullmatch(r'pas(\d+)[a-z]?', p)
    if not m:
        raise Oprit(f'„{p}”: pasul se scrie pasNNN')
    return int(m[1])


def tinte(s, dupa):
    """Tintele neatinse; o tinta care nu se poate masura e o eroare."""
    rau = []
    for x in s.split():
        m = re.fullmatch(r'([a-z_]+)(<=|>=|<|>|=)(\d+)', x)
        if not m or m[1] not in dupa:
            raise Oprit(f'tinta „{x}”: se scrie nume, semn, cifra (nume: {", ".join(dupa)})')
        a, b = dupa[m[1]], int(m[3])
        if not {'<': a < b, '>': a > b, '=': a == b, '<=': a <= b, '>=': a >= b}[m[2]]:
            rau.append(f'{x} (e {a})')
    return rau


def ids_teste():
    t = re.findall(r'^([tu]) ([TU]\d+) +(\w+) +"((?:[^"\\]|\\.)*)"', text('teste-garda.sh'), re.M)
    if not t:
        raise Oprit('teste-garda.sh: niciun test citit')
    return {x[1]: x for x in t}


def exista(x, i):
    if re.fullmatch(r'[TU]\d+', x):
        return x in i['teste']
    if re.fullmatch(r'Q\d+', x):
        return x in i['intrebari']
    if x.startswith('U:'):
        return os.path.isfile(os.path.join(AICI, x[2:]))
    return False


def scoate_baza(b, f):
    r = subprocess.run(['git', '-C', HUB, 'show', f'{b}:scripts/{f}'], capture_output=True)
    return r.stdout.decode('utf-8', 'replace') if r.returncode == 0 else ''


def verifica():
    rau = []; ok = []; at = []
    teste = ids_teste(); ti = reg('tinta.tsv', 9); le = reg('lectii.tsv', 5); q = {c[0] for c in reg('intrebari.tsv')}
    inc = {c[0] for c in reg('incidente.tsv', 10)}; i = dict(teste=teste, intrebari=q)
    puncte = {c[0] for c in ti}; lid = [c[0] for c in le]
    # 1. nimic nu dispare pe tacute
    ies = {(c[0], c[1]) for c in reg('iesite.tsv', 4, True) if len(c[3].split()) >= 3 or rau.append(f'iesite.tsv, „{c[1]}”: motivul lipseste (minim 3 cuvinte)')}
    acum = {'tinta.tsv': puncte, 'lectii.tsv': set(lid), 'intrebari.tsv': q, 'teste-garda.sh': set(teste),
            'pasi.tsv': {c[0] for c in reg('pasi.tsv', 9)}, 'cititori.tsv': {c[0] for c in reg('cititori.tsv', 4)}}
    # pas276 (P48): listele care linistesc garda.  Proba din 2 ian. 2027: un tipar sters din retrase.txt, o exceptie
    # de un cuvant si un capitol scos din registrul subiectelor treceau fara niciun semn.
    def linii(t, tot=True):
        return {(l if tot else l.split('\t')[0]) for l in t.split('\n') if l.strip() and l[0] != '#'}
    LISTE = {'certitudini.txt': True, 'certitudini-ok.txt': True, 'retrase.txt': True, 'domenii-primare.tsv': False, 'capitole-subiecte.tsv': None}
    def cheile(f, t):
        return {'#'.join(l.split('\t')[:2]) for l in t.split('\n') if l.strip() and l[0] != '#'} if LISTE[f] is None else linii(t, LISTE[f])
    for f in LISTE:
        acum[f] = cheile(f, text(f))
        if not acum[f]:
            rau.append(f'{f}: nicio linie citita — lista e goala')
    for x in sorted(acum['certitudini-ok.txt']):
        if len(x.split('\t')[-1].split()) < 3:
            rau.append(f'certitudini-ok.txt: „{x}” — o exceptie are cel putin 3 cuvinte; una mai scurta ar linisti tot site-ul')
    baze = 0
    for f, are in acum.items():
        for b in ('HEAD', 'origin/main'):
            v = scoate_baza(b, f); baze += bool(v)
            vechi = set(re.findall(r'^[tu] ([TU]\d+) ', v, re.M)) if f.endswith('.sh') else cheile(f, v) if f in LISTE else {l.split('\t')[0] for l in v.split('\n') if l.strip() and l[0] != '#'}
            for x in sorted(vechi - are):
                if (f, x) not in ies:
                    rau.append(f'{f}: „{x}” a disparut — nimic nu iese pe tacute: iesite.tsv, cu motiv')
            if f == 'lectii.tsv':
                tx = {c[0]: c[4] for c in le}
                for l in v.split('\n'):
                    c = l.split('\t')
                    if len(c) == 5 and l[0] != '#' and c[0] in tx and tx[c[0]] != c[4]:
                        rau.append(f'lectii.tsv, „{c[0]}”: textul lectiei s-a schimbat fata de {b} — o lectie noua primeste id nou')
            if f in ('cititori.tsv', 'pasi.tsv'):   # modelul unui cititor si inceputul unei fise nu se rescriu
                k = 4 if f == 'pasi.tsv' else 3
                cu = {c[0]: c[:k] for c in reg(f)}
                for l in v.split('\n'):
                    c = l.split('\t')
                    if l.strip() and l[0] != '#' and c[0] in cu and cu[c[0]] != c[:k]:
                        rau.append(f'{f}, „{c[0]}”: rescris fata de {b} — ce s-a scris atunci ramane')
    for f, x in ies:
        if x in acum.get(f, ()):
            rau.append(f'iesite.tsv: „{x}” e inca in {f}')
    if baze:
        ok.append('puncte, lectii, intrebari, teste, fise, cititori si cele 5 liste care linistesc garda: nimic disparut fata de ultimul commit si de ce e publicat')
    else:
        at.append('fara istoria git nu se poate vedea daca a disparut ceva din registre')
    if suma('scripts/reguli-vechi.tsv') != VECHI:
        rau.append('reguli-vechi.tsv s-a schimbat: locul unei reguli sau lectii vechi nu se muta pe tacute (amprenta VECHI, in pas.py)')
    # 2. facut = dovedit
    for c in ti:
        if c[3] == 'FACUT' and c[0] not in FACUTE:
            m = re.search(r'proba: ([^;]+)', c[4])
            if not m or not all(exista(x, i) for x in m[1].split()):
                rau.append(f'tinta.tsv, „{c[0]}”: FACUT fara „proba: ” cu teste sau unelte care exista (T.., U.., U:script) — facut inseamna dovedit')
    # pas270 (P17): un punct UNIT ramane deschis, sub capul lui; capul nu se inchide inaintea lor si nu e mai usor
    O = {'Grav': 3, 'Mediu': 2, 'Usor': 1}; pe = {c[0]: c for c in ti}; sub = collections.defaultdict(set)
    for c in ti:
        if c[3] == 'UNIT':
            m = re.match(r'in ([A-Z]\d+);', c[4]); h = pe.get(m[1]) if m else None
            if not h or h[3] not in ('DE_FACUT', 'DESCHIS'):
                rau.append(f'tinta.tsv, „{c[0]}”: UNIT cere in nota „in C..;”, un punct inca deschis — altfel se pierde'); continue
            sub[h[0]].add(c[0])
            if O.get(h[8], 0) < O.get(c[8], 9):
                rau.append(f'tinta.tsv, „{h[0]}”: mai usor decat „{c[0]}”, pe care il cuprinde')
    for c in ti:
        m = re.match(r'cuprinde: ([^;]+);', c[4])
        for x in m[1].split() if m else ():
            if x not in pe or (x not in sub[c[0]] and pe[x][3] not in ('FACUT', 'ACCEPTAT')):
                rau.append(f'tinta.tsv, „{c[0]}”: cuprinde „{x}”, care nu mai e nici sub el, nici inchis')
    if sub:
        ok.append(f'tinta.tsv: {sum(map(len, sub.values()))} puncte unite sub {len(sub)}, fiecare cu locul lui')
    # capul unghiului: regulile 1, 7 si 8 pe nivelul 0, iar textul lui, primul in context
    nv = {c[0]: c[6] for c in reg('reguli-proiect.tsv', 8)}
    ctx = re.sub(r'\s+', ' ', open(os.path.join(HUB, DOC[0]), encoding='utf-8').read()); a0 = ctx.find('CAPUL UNGHIULUI')
    if any(nv.get(x) != '0' for x in ('R01', 'R07', 'R08')) or not 0 < a0 < ctx.find('REGULILE — ') or any(ctx.find(x) < a0 for x in ('Căutăm răul înainte să crească și alegem soluția', 'Ne verificăm permanent, la început și la sfârșit')):
        rau.append('capul unghiului (regulile 1, 7 si 8) nu mai sta deasupra: nivelul 0 in reguli-proiect.tsv si textul lui, inaintea regulilor, in context')
    # 3. lectiile
    for x in {x for x in lid if lid.count(x) > 1}:
        rau.append(f'lectii.tsv: „{x}” de doua ori')
    fp = 0
    for c in le:
        p = [] if c[2] == '-' else c[2].split()
        if not re.fullmatch(r'E\d\d+', c[0]) or c[1] not in ('OPRESTE', 'ANUNTA', 'OM') or len(c[4].split()) < 5:
            rau.append(f'lectii.tsv, „{c[0]}”: rand stricat (E.., OPRESTE/ANUNTA/OM, lectia in cuvinte)'); continue
        if c[1] != 'OM' and not p:
            rau.append(f'lectii.tsv, „{c[0]}”: {c[1]} fara proba — daca nu o verifica masina, se scrie OM')
        if c[1] != 'OM' and any(x[0] == 'Q' for x in p):
            rau.append(f'lectii.tsv, „{c[0]}”: o intrebare nu e masina — treapta e OM')
        for x in p:
            if not exista(x, i):
                rau.append(f'lectii.tsv, „{c[0]}”: proba „{x}” nu exista')
        fp += c[1] == 'OM' and not p
    if fp > FARA_PROBA:
        rau.append(f'lectiile fara nicio verificare au crescut: {fp}, plafonul e {FARA_PROBA}')
    num = 0
    for f in DOC:
        t = re.sub(r'<[^>]+>', '', open(os.path.join(HUB, f), encoding='utf-8').read())
        for m in re.finditer(r'Lecția\b(?: (E\d+))?', t):
            num += 1
            if not m[1] or m[1] not in lid:
                rau.append(f'{f}: „{t[m.start():m.start() + 60].strip()}” — o lectie scrisa aici trimite la lectii.tsv (Lecția E..)')
    n = collections.Counter(c[1] for c in le)
    ok.append(f'lectii.tsv: {len(le)} lectii, intr-o singura casa: {n["OPRESTE"]} oprite de masina, {n["ANUNTA"]} anuntate, {n["OM"]} doar la om; {num} trimiteri din ghid si context')
    if fp:
        at.append(f'{fp} lectii pe care nu le verifica nimic, nici o intrebare (datoria, plafon {FARA_PROBA}; scade, nu creste)')
    # 4. un test cauta un mesaj al lui
    for k, x in sorted(teste.items()):
        if x[2] in ('PICA', 'SEMNAL') and (GENERIC.match(x[3]) or x[3] == '-'):
            rau.append(f'teste-garda.sh, {k}: mesajul „{x[3]}” apare oricand — testul nu mai dovedeste nimic')
    # 5. cititorii au model
    cit = {c[0]: c for c in reg('cititori.tsv', 4)}
    for f, k in (('citiri.tsv', 3), ('verdicte.tsv', 5)):
        for x in sorted({c[k] for c in reg(f, 7, True)} - set(cit)):
            rau.append(f'{f}: cititorul „{x}” nu e in cititori.tsv — nu se stie ce model a citit')
    for c in cit.values():
        if c[1] not in ('model', 'om') or len(c[2]) < 3:
            rau.append(f'cititori.tsv, „{c[0]}”: fel (model, om) si numele modelului')
    # 6. fisa pasului
    fi = reg('pasi.tsv', 9); acumt = tablou()
    for c in fi:
        nr(c[0])
        if c[8] not in ('DESCHIS', 'INCHIS'):
            rau.append(f'pasi.tsv, „{c[0]}”: stare „{c[8]}” (DESCHIS, INCHIS)'); continue
        for x in c[1].split():
            if x not in puncte and ('tinta.tsv', x) not in ies:
                rau.append(f'pasi.tsv, „{c[0]}”: punctul „{x}” nu e in tinta.tsv')
        citit(c[2])
        if c[8] == 'INCHIS':
            d = citit(c[5]); ne = tinte(c[3], d)
            if ne and not re.search(r'NEATINS: \S+ \S+ \S+', c[6]):
                rau.append(f'pasi.tsv, „{c[0]}”: tinta neatinsa: {", ".join(ne)} — se spune: „NEATINS: de ce”')
            if not re.fullmatch(r'niciunul: \S+ \S+ \S+.*', c[7]) and not all(x in puncte | inc | set(lid) or ('tinta.tsv', x) in ies for x in c[7].split()):
                rau.append(f'pasi.tsv, „{c[0]}”: raul gasit „{c[7][:50]}” — id-uri din tinta, incidente sau lectii, sau „niciunul: ce s-a cautat”')
    u = fi[-1]
    m = re.match(r'(pas(\d+)[a-z]?)\b', subprocess.run(['git', '-C', HUB, 'log', '-1', '--format=%s'], capture_output=True).stdout.decode('utf-8', 'replace'))
    if m and int(m[2]) >= DE_LA and not any(nr(c[0]) == int(m[2]) and c[8] == 'INCHIS' for c in fi):
        rau.append(f'{m[1]} e comis fara fisa inchisa in pasi.tsv — pas.py --sfarsit {m[1]}')
    if u[8] == 'DESCHIS':
        at.append(f'fisa lui {u[0]} e deschisa: se inchide inainte de commit')
    else:
        dif = [f'{k}: fisa {v}, acum {acumt.get(k)}' for k, v in citit(u[5]).items() if acumt.get(k) != v]
        if dif:
            rau.append(f'pasi.tsv, „{u[0]}”: tabloul nu mai e cel de la inchidere ({"; ".join(dif)}) — pas.py --sfarsit')
        if u[4].split(' | ')[-1] != documente():
            rau.append(f'contextul sau ghidul s-a schimbat dupa inchiderea lui {u[0]} — se reciteste fata de reguli, apoi pas.py --sfarsit')
        else:
            ok.append(f'fisa lui {u[0]}, inchisa: {u[2]}  ->  {u[5]}; contextul si ghidul, neschimbate de atunci')
    return rau, ok, at


def scrie(rows):
    t = text('pasi.tsv'); h = ''.join(l + '\n' for l in t.split('\n') if l.startswith('#'))
    with open(os.path.join(AICI, 'pasi.tsv'), 'w', encoding='utf-8') as f:
        f.write(h + ''.join('\t'.join(c) + '\n' for c in rows))


def arata(t, v=None):
    for k, x in t.items():
        print(f'    {k:<12}{x:>6}' + (f'   (la inceput {v[k]})' if v and k in v and v[k] != x else ''))


def main(a):
    if a == ['--tablou']:
        t = tablou(); fi = reg('pasi.tsv', 9); print(f'  UNDE SUNTEM (ultima fisa: {fi[-1][0]}, {fi[-1][8]})'); arata(t)
        for c in reg('tinta.tsv', 9):
            if c[3] in ('DE_FACUT', 'DESCHIS') and c[8] == 'Grav':
                print(f'    Grav {c[0]}: {c[1][:95]}')
        # pas276 (P57): termenele din 30 de zile; garda vorbeste doar dupa ce un termen a trecut
        r = subprocess.run(['sh', os.path.join(AICI, 'tablou.sh')], capture_output=True)
        z = r.stdout.decode('utf-8', 'replace').split('\n[2] ')[0].split('\n[1] ')
        if r.returncode or len(z) != 2:
            raise Oprit('tablou.sh nu a raspuns: termenele nu se cunosc')
        print('  TERMENE, depasite si in urmatoarele 30 de zile (tablou.sh):'); print('\n'.join('  ' + l for l in z[1].split('\n')[1:] if l.strip()))
        return 0
    if a == ['--verifica']:
        rau, ok, at = verifica()
        for e, l in (('PROBLEMA', sorted(set(rau))), ('OK      ', ok), ('ATENTIE ', at)):
            for x in l:
                print(f'  {e} {x}')
        print('  GATA')
        return 0
    if len(a) == 5 and a[0] == '--inceput':
        nr(a[1]); fi = reg('pasi.tsv', 9, True); t = tablou()
        if fi and fi[-1][8] == 'DESCHIS':
            raise Oprit(f'fisa lui {fi[-1][0]} e inca deschisa — intai se inchide')
        if any(c[0] == a[1] for c in fi):
            raise Oprit(f'{a[1]} are deja fisa')
        tinte(a[3], t)
        p = {c[0] for c in reg('tinta.tsv', 9)}
        if not a[2].split() or [x for x in a[2].split() if x not in p] or len(a[4].split()) < 5:
            raise Oprit('punctele trebuie sa fie din tinta.tsv, iar motivul ordinii, in cel putin 5 cuvinte')
        fi.append([a[1], ' '.join(a[2].split()), scris(t), ' '.join(a[3].split()), a[4].replace('|', ',').replace('\t', ' '), '-', '-', '-', 'DESCHIS']); scrie(fi)
        print(f'  fisa lui {a[1]}, deschisa; tabloul la inceput:'); arata(t); return 0
    if len(a) == 4 and a[0] == '--sfarsit':
        fi = reg('pasi.tsv', 9); c = fi[-1]
        if c[0] != a[1]:
            raise Oprit(f'ultima fisa e a lui {c[0]}')
        t = tablou(); c[5] = scris(t); c[6] = a[2].replace('\t', ' '); c[7] = a[3].replace('\t', ' '); c[8] = 'INCHIS'
        c[4] = c[4].split(' | ')[0] + ' | ' + documente(); scrie(fi)
        print(f'  fisa lui {a[1]}, inchisa:'); arata(t, citit(c[2]))
        ne = tinte(c[3], t)
        if ne:
            print('  NEATINS: ' + ', '.join(ne))
        return 0
    print(__doc__); return 2


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1:]))
    except (Oprit, OSError) as e:
        print(f'  PROBLEMA pas.py: {e}'); sys.exit(1)
