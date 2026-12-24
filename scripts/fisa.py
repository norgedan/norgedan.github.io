#!/usr/bin/env python3
"""fisa.py — fisa unui document intreg, pentru verificarea la sursa pe documente (pas239, C74).

  python3 -I fisa.py DOC FOLDER        ex.  corpus3-2 /home/bogdan/Downloads
  python3 -I fisa.py --proba           probele fisei, pe pagini false, fara retea

In FOLDER:
  fisa-DOC.html        scrisa de fiecare data: fiecare propozitie, numerotata (cap9.12), RO langa NO,
                       cu semnele ei, dovezile pe care le avem si, daca exista, hotararea propusa
  lot-DOC.tsv          scris de fiecare data: adresele de citit, pentru citeste-sursa.py --lot
  completari-DOC.tsv   CITIT, niciodata suprascris; daca lipseste, se scrie gol (un rand pe propozitie):
                       nr  amprenta  fel  hotarare  gravitate  text-RO-nou  text-NO-nou  motiv
  surse-DOC.tsv        CITIT, daca exista: sursele noi, in forma lui surse.tsv (id = nr-ul din fisa
                       sau id-ul afirmatiei), deci si pentru citeste-sursa.py --confrunta

  fel:       FAPT ESTIMARE INTERPRETARE CREDINTA REFLECTIE TITLU, sau „-” (nehotarat)
  hotarare:  BUN (ramane)  SCHIMB (text nou)  SCOT  sau „-” (nehotarat)
  gravitate: Grav (se aproba separat) sau „-”
Un capitol e „GATA DE APROBAT” doar cand fiecare propozitie are fel si hotarare, iar fiecare FAPT sau
ESTIMARE care ramane are o dovada: in registru (surse.tsv) sau in surse-DOC.tsv, cu citat exact.

Semnele sunt ale masinii, nu un verdict: [id] afirmatie marcata, C cifra sau data, S superlativ,
N nume propriu (si la inceput de propozitie, daca apare ca nume in alta parte a documentului).  O propozitie fara semn poate fi tot un fapt: de aceea
fisa le arata pe TOATE.  Santinela: textul fisei == textul din textcap.awk (cel amprentat de garda),
litera cu litera, si marcajele == cele din index.sh; altfel nu se scrie nimic (iesire 2).
Iesire: 0 = fisa scrisa; 1 = scrisa, dar completarile nu se potrivesc (se spune unde); 2 = nescrisa.
Doar citeste paginile si registrele; nu face parte din garda.
"""
import hashlib, html, os, re, shutil, subprocess, sys, tempfile, urllib.parse
from html.parser import HTMLParser

AICI = os.path.dirname(os.path.abspath(__file__))
BLOC = set('p li h2 h3 h4 h5 h6 div td th tr table section blockquote ul ol dd dt dl figure figcaption cite br button header main aside nav'.split())
FELURI = ('FAPT', 'ESTIMARE', 'INTERPRETARE', 'CREDINTA', 'REFLECTIE', 'TITLU', '-')
HOTARARI = ('BUN', 'SCHIMB', 'SCOT', '-')
DECOR = ('chapter-label', 'divider')
ANTET = '# nr\tamprenta\tfel\thotarare\tgravitate\ttext-RO-nou\ttext-NO-nou\tmotiv'

class Oprit(Exception):
    pass

def strans(t):
    return re.sub(r'\s+', '', t.replace(' ', ' '))

def curat(t):
    return re.sub(r'\s+', ' ', t).strip()

class Pagina(HTMLParser):
    """Capitolele unei pagini: {pozitie: [(tag, clasa, [(text, id-marcaj)])]}; capitol = de la <h2> la <h2>,
    ca in textcap.awk: fara comentarii, script, style, randul de tema si semnul de dovada."""
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.cap, self.poz, self.taie = {}, 0, None
        self.sare, self.sare_n, self.marc, self.marc_n = None, 0, None, 0
        self.stiva, self.buc = [], []
    def inchide(self):
        if self.poz and any(t.strip() for t, _ in self.buc):
            tag, cl = self.stiva[-1] if self.stiva else ('', '')
            self.cap[self.poz].append((tag, cl, self.buc))
        self.buc = []
    def sfarsit(self):
        # ultimul capitol se opreste la primul </main>, </body> sau <footer>; daca mai vine un <h2>,
        # textul dintre ele ramane la capitolul dinainte (Corpus III are text dupa </main>)
        self.inchide()
        if self.poz and self.taie is None:
            self.taie = len(self.cap[self.poz])
    def handle_starttag(self, tag, at):
        at = dict(at); cl = at.get('class') or ''
        if self.sare:
            self.sare_n += tag == self.sare; return
        if tag in ('script', 'style') or (tag == 'p' and cl == 'nd-tema') or (tag == 'a' and cl == 'nd-dov'):
            self.sare, self.sare_n = tag, 1; return
        if tag == 'footer':
            self.sfarsit()
        if tag in BLOC:
            self.inchide()
            if tag != 'br':
                self.stiva.append((tag, cl))
        if tag == 'h2':
            self.poz += 1; self.cap[self.poz] = []; self.taie = None
        if tag == 'span':
            if self.marc:
                self.marc_n += 1
            elif 'data-afirmatie' in at:
                self.marc, self.marc_n = at['data-afirmatie'], 1
    def handle_endtag(self, tag):
        if self.sare:
            if tag == self.sare:
                self.sare_n -= 1
                if self.sare_n == 0:
                    self.sare = None
            return
        if tag in ('main', 'body'):
            self.sfarsit()
        if tag in BLOC:
            self.inchide()
            for i in range(len(self.stiva) - 1, -1, -1):
                if self.stiva[i][0] == tag:
                    del self.stiva[i:]; break
        if tag == 'span' and self.marc:
            self.marc_n -= 1
            if self.marc_n == 0:
                self.marc = None
    def handle_data(self, t):
        if self.sare or not self.poz:
            return
        if self.buc and self.buc[-1][1] == self.marc:
            self.buc[-1] = (self.buc[-1][0] + t, self.marc)
        else:
            self.buc.append((t, self.marc))

def citeste_pagina(cale):
    p = Pagina()
    with open(cale, encoding='utf-8') as h:
        p.feed(h.read())
    p.close(); p.inchide()
    if p.taie is not None:
        del p.cap[p.poz][p.taie:]
    return p.cap

ABREV = re.compile(r'(?:^|[\s(„«])(?:[A-ZĂÂÎȘȚÆØÅ]|nr|art|alin|dr|sf|st|vs|cca|ex|pag|p|sec|mil|mld|aprox|kl|ca|jf|f\.eks|bl\.a|op|ed|et al|prof|gen|col|hr|min|î|d|e)\.$', re.I)
def propozitii(t):
    """Taie dupa . ! ? … urmat de spatiu si de inceput de propozitie; nu dupa abrevieri si initiale."""
    r, a = [], 0
    for m in re.finditer(r'[.!?…]+[”"»)]*\s+(?=[A-ZĂÂÎȘȚÆØÅ„«"(0-9—])', t):
        if ABREV.search(t[a:m.end()].rstrip()):
            continue
        if t[m.end()].isdigit() and re.search(r'\d\.\s+$', t[a:m.end()]):
            continue
        r.append(t[a:m.end()]); a = m.end()
    r.append(t[a:])
    return [x for x in r if x.strip()]

def superlative():
    """Tiparele din risc.awk ([19]), citite de acolo: o singura lista."""
    with open(os.path.join(AICI, 'risc.awk'), encoding='utf-8') as h:
        m = re.search(r'SUPERL_IMPLICIT = "([^"]+)"', h.read())
    if not m:
        raise Oprit('lista de superlative nu se gaseste in risc.awk')
    return m.group(1).split('|')

LIT = 'a-zăâîșțæøå'
MARE = 'A-ZĂÂÎȘȚÆØÅ'
def nume_proprii(texte):
    """Cuvintele cu litera mare dupa un cuvant cu litera mica, undeva in document: „Iranul”, „Rusia”.  Cu ele
    se recunoaste un nume si cand incepe propozitia („Iranul spanzura tineri...” nu avea niciun semn)."""
    return {m for t in texte for m in re.findall(f'(?<=[{LIT}] )[{MARE}][{LIT}{MARE}-]*[{LIT}{MARE}]', t)}

def semne(t, sup, nume=()):
    s = ''
    if re.search(r'\d', re.sub(r'\d+:\d+(?:[-–]\d+)?', '', t)):
        s += 'C'
    if any(x in t.lower() for x in sup):
        s += 'S'
    prim = re.match(r'[^\w]*([\w-]+)', t)
    if re.search(f'[{LIT}0-9][”"»)]?,? [„«"(]?[{MARE}][\\w-]', t) or (prim and prim.group(1) in nume):
        s += 'N'
    return s

def randuri_bloc(b):
    """Un bloc -> [(text, id-marcaj)]: afirmatia marcata intreaga, restul pe propozitii."""
    r = []
    for t, m in b[2]:
        for x in ([t] if m else propozitii(t)):
            if re.search(r'\w', x):
                r.append((curat(x), m))
            elif r:   # doar punctuatie („.” dupa un marcaj): ramane la propozitia dinainte
                r[-1] = (r[-1][0] + x.strip(), r[-1][1])
    return r

def amprenta(t):
    return hashlib.sha256(t.encode('utf-8')).hexdigest()[:10]

def tsv(cale, n):
    r = []
    with open(cale, encoding='utf-8') as h:
        for i, l in enumerate(h, 1):
            l = l.rstrip('\r\n')
            if not l.strip() or l.startswith('#'):
                continue
            c = l.split('\t')
            if len(c) != n or not all(x.strip() for x in c):
                raise Oprit(f'{cale}, randul {i}: {n} coloane, niciuna goala (are {len(c)})')
            r.append(c)
    return r

def comanda(*a, **k):
    p = subprocess.run(a, capture_output=True, env={**os.environ, 'LC_ALL': 'C'}, **k)
    if p.returncode:
        raise Oprit(f'{os.path.basename(a[1])}: iesire {p.returncode}: {p.stderr.decode("utf-8", "replace").strip()[:300]}')
    return p.stdout.decode('utf-8', 'replace')

def santinela(cap, cale, idx, limba):
    """Textul si marcajele citite aici == cele citite de garda (textcap.awk, index.sh)."""
    tc = {}
    for l in comanda('awk', '-f', os.path.join(AICI, 'textcap.awk'), cale).split('\n'):
        if l:
            n, _, t = l.split('\t', 2); tc[int(n)] = t
    if not tc or sorted(tc) != sorted(cap) or sorted(idx) != sorted(cap):
        raise Oprit(f'{limba}: capitole diferite — fisa {sorted(cap)}, textcap.awk {sorted(tc)}, index.sh {sorted(idx)}')
    for n in cap:
        a = strans(''.join(t for b in cap[n] for t, _ in b[2])); b = strans(html.unescape(tc[n]))
        if a != b:
            i = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
            raise Oprit(f'{limba}, capitolul {n}: textul fisei difera de textcap.awk la „{a[max(0, i - 20):i + 30]}” / „{b[max(0, i - 20):i + 30]}”')
        ids = [m for b in cap[n] for m in dict.fromkeys(m for _, m in b[2] if m)]
        if ids != [x for x in idx[n]['ids'].split() if x != '-']:
            raise Oprit(f'{limba}, capitolul {n}: marcaje diferite — fisa {ids}, index.sh {idx[n]["ids"]}')

def aduna(doc, folder):
    """Tot ce intra in fisa; nimic nu se scrie inainte de santinele."""
    man = [c for c in tsv(os.path.join(AICI, 'documente.tsv'), 7) if c[0] == doc]
    if not man:
        raise Oprit(f'documentul „{doc}” nu e in documente.tsv')
    rad = os.path.dirname(os.path.dirname(AICI))
    caile = {'ro': os.path.join(rad, man[0][2], man[0][3]), 'no': os.path.join(rad, man[0][2], man[0][4])}
    idx = {'ro': {}, 'no': {}}; hin = []
    for l in comanda('sh', os.path.join(AICI, 'index.sh'), doc).split('\n'):
        c = l.split('\t')
        if len(c) >= 7 and c[0] == doc and int(c[2]) > 0:
            idx[c[1]][int(c[2])] = dict(anc=c[3], ids=c[5], titlu=c[6]); hin.append('\t'.join(c[:4] + [c[6]]))
    pagini = {}
    for li in ('ro', 'no'):
        pagini[li] = citeste_pagina(caile[li]); santinela(pagini[li], caile[li], idx[li], li.upper())
    per = {}
    for l in comanda('awk', '-F\t', '-f', os.path.join(AICI, 'harta.awk'), input=('\n'.join(hin) + '\n').encode()).split('\n'):
        c = l.split('\t')
        if c[0] == 'MAP':
            per[int(c[2])] = int(c[3])
    risc = {}
    tc = comanda('awk', '-f', os.path.join(AICI, 'textcap.awk'), caile['ro'])
    intrare = ''.join(f'{doc}\tro\t{l}\n' for l in tc.split('\n') if l)
    for l in comanda('awk', '-f', os.path.join(AICI, 'risc.awk'), input=intrare.encode()).split('\n'):
        c = l.split('\t')
        if len(c) > 4:
            risc[int(c[2])] = (int(c[3]), int(c[4]))
    sup = superlative(); capitole = []
    nume = nume_proprii(curat(''.join(t for t, _ in b[2])) for q in pagini['ro'].values() for b in q)
    for n in sorted(pagini['ro']):
        anc = idx['ro'][n]['anc']
        bro = [b for b in pagini['ro'][n] if b[1] not in DECOR][1:]   # [0] = titlul <h2>
        bno = [b for b in pagini['no'].get(per.get(n), []) if b[1] not in DECOR][1:]
        la_fel = [b[0] for b in bro] == [b[0] for b in bno]
        rr, k = [], 0
        for i, b in enumerate(bro):
            ro = randuri_bloc(b); no = randuri_bloc(bno[i]) if la_fel else []
            unu = len(ro) == len(no) and [m for _, m in ro] == [m for _, m in no]
            for j, (t, m) in enumerate(ro):
                k += 1
                tno = no[j][0] if unu else (' '.join(x for x, _ in no) if j == 0 else '')
                rr.append(dict(nr=f'{anc}.{k:02d}', ro=t, no=tno, no_bloc=not unu and bool(tno), marc=m, sem=semne(t, sup, nume),
                               titlu=b[0] in ('h3', 'h4', 'h5') or bool(re.fullmatch(r'(Capitolul|CAPITOLUL) [IVXL]+|Concluzie|CONCLUZIE', t)) or 'title' in b[1] or 'label' in b[1], bloc=j == 0, amp=amprenta(t)))
        capitole.append(dict(anc=anc, titlu=idx['ro'][n]['titlu'], titlu_no=idx['no'].get(per.get(n), {}).get('titlu', '—'), randuri=rr,
                             risc=risc.get(n, (0, 0)), no_altfel=None if la_fel else [' '.join(x for x, _ in randuri_bloc(b)) for b in bno]))
    return dict(doc=doc, titlu=man[0][5], capitole=capitole)

def registre(d, folder):
    doc = d['doc']
    d['af'] = {c[0]: c for c in tsv(os.path.join(AICI, 'afirmatii.tsv'), 8)}
    d['src'] = {}
    for c in tsv(os.path.join(AICI, 'surse.tsv'), 6):
        d['src'].setdefault(c[0], []).append(c)
    d['ver'] = {c[1]: c for c in tsv(os.path.join(AICI, 'capitole-verificate.tsv'), 8) if c[0] == doc}
    d['noi'], d['comp'], d['rau'] = {}, {}, []
    nrs = {r['nr']: r for c in d['capitole'] for r in c['randuri']}
    ids = {r['marc'] for r in nrs.values() if r['marc']}
    f = os.path.join(folder, f'surse-{doc}.tsv')
    if os.path.exists(f):
        for c in tsv(f, 6):
            d['noi'].setdefault(c[0], []).append(c)
            if c[0] not in nrs and c[0] not in ids:
                d['rau'].append(f'surse-{doc}.tsv: „{c[0]}” nu e nici un nr din fisa, nici o afirmatie a documentului')
    f = os.path.join(folder, f'completari-{doc}.tsv')
    d['are_comp'] = os.path.exists(f)
    if d['are_comp']:
        for c in tsv(f, 8):
            nr = c[0]
            if nr.endswith(('.NO', '.00')):   # pas252: ale registrului randurilor (randuri.py)
                continue
            if nr not in nrs:
                d['rau'].append(f'{nr}: nu mai exista in pagina'); continue
            if nr in d['comp']:
                d['rau'].append(f'{nr}: scris de doua ori'); continue
            if c[1] != nrs[nr]['amp']:
                d['rau'].append(f'{nr}: textul din pagina s-a schimbat de la completare — hotararea nu se mai ia in seama'); continue
            if c[2] not in FELURI or c[3] not in HOTARARI or c[4] not in ('Grav', '-'):
                d['rau'].append(f'{nr}: fel, hotarare sau gravitate necunoscute („{c[2]}”, „{c[3]}”, „{c[4]}”)'); continue
            if c[3] == 'SCHIMB' and '-' in (c[5], c[6], c[7]):
                d['rau'].append(f'{nr}: SCHIMB cere textul nou RO, textul nou NO si motivul')
            if c[3] == 'SCOT' and c[7] == '-':
                d['rau'].append(f'{nr}: SCOT cere motivul')
            d['comp'][nr] = c
    for c in d['capitole']:
        neh, fara = [], []
        for r in c['randuri']:
            x = d['comp'].get(r['nr'])
            if r['titlu'] and not set(r['sem']) & {'C', 'S'} and not x:
                continue
            if not x or x[2] == '-' or x[3] == '-':
                neh.append(r['nr']); continue
            ds = d['noi'].get(r['nr'], []) + (d['src'].get(r['marc'], []) + d['noi'].get(r['marc'], []) if r['marc'] else [])
            if x[2] in ('FAPT', 'ESTIMARE') and x[3] != 'SCOT' and not any(s[5] != '-' for s in ds):
                fara.append(r['nr'])
        c['neh'], c['fara'] = neh, fara
    return d

def e(t):
    return html.escape(t, quote=True)

CSS = '''body{font:16px/1.5 system-ui,sans-serif;max-width:76rem;margin:0 auto;padding:1rem;background:#fff;color:#1b1f24}
h1{font-size:1.5rem}h2{margin-top:3rem;border-top:3px solid #1f4e79;padding-top:.6rem;font-size:1.25rem}a{color:#1f4e79}
table{border-collapse:collapse;width:100%}td,th{border:1px solid #c9d1d9;padding:.45rem .55rem;vertical-align:top;text-align:left;overflow-wrap:anywhere}
th{background:#eef3f8;overflow-wrap:normal}.f{table-layout:fixed}.nr{white-space:nowrap;font-family:monospace}.no{color:#4a5560}.t td{background:#f5f7f9;font-weight:600}
.s{display:inline-block;border-radius:4px;padding:0 .4rem;margin:0 .2rem .2rem 0;font-size:.85rem;border:1px solid #8a94a0}
.m{background:#dcefe0;border-color:#4c8a5a}.c{background:#fff1cc;border-color:#b48a1a}.sup{background:#fbdcd5;border-color:#b5523c}.g{background:#b3261e;color:#fff}
.nou{background:#e3f4e6;padding:.3rem .4rem;margin-top:.4rem}.vechi{text-decoration:line-through;color:#7a2a20}.mic{font-size:.88rem}.nu{color:#9b2c1c}.da{color:#1d6b34}
@media(prefers-color-scheme:dark){body{background:#15191e;color:#e3e7eb}a{color:#8fc1ee}th{background:#232b34}td,th{border-color:#3b4650}.no{color:#aab4be}.t td{background:#1d242b}
.m{background:#1f4029}.c{background:#4b3c0e}.sup{background:#55251b}.nou{background:#1c3a25}.vechi{color:#f0a79a}.nu{color:#f3a394}.da{color:#8fd6a3}}
@media print{h2{break-before:page}}'''

def pagina(d):
    o = []; w = o.append; doc = d['doc']
    tot = sum(not r['titlu'] for c in d['capitole'] for r in c['randuri']); tit = sum(len(c['randuri']) for c in d['capitole']) - tot
    w(f'<!DOCTYPE html><html lang="ro"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Fișa {e(doc)}</title><style>{CSS}</style></head><body>')
    w(f'<h1>Fișa documentului {e(doc)}</h1><p>{e(d["titlu"])}. {len(d["capitole"])} capitole, {tot} rânduri de text și {tit} titluri. Generată de <code>scripts/fisa.py</code>; nu se scrie de mână.</p>')
    w('<p class="mic">Semnele sunt ale mașinii, nu un verdict: <span class="s m">id</span> afirmație marcată, cu dovezi în registru · <span class="s c">cifră</span> cifră sau dată · <span class="s sup">superlativ</span> · <span class="s">nume</span> nume propriu. Un rând fără semn poate fi tot un fapt; de aceea sunt toate aici.</p>')
    grav = [r for c in d['capitole'] for r in c['randuri'] if d['comp'].get(r['nr'], [''] * 8)[4] == 'Grav']
    if grav:
        w('<h3>Grav — se aprobă separat, unul câte unul</h3><ul>' + ''.join(f'<li><a href="#{e(r["nr"])}">{e(r["nr"])}</a> {e(r["ro"][:160])}</li>' for r in grav) + '</ul>')
    w('<table><tr><th>Capitol</th><th>Titlu</th><th>Rânduri</th><th>Marcate</th><th>Nemarcate, cu cifră sau superlativ</th><th>Nemarcate, cu nume</th><th>Risc [19]</th><th>Starea</th></tr>')
    for c in d['capitole']:
        rr = [r for r in c['randuri'] if not r['titlu']]
        nem = [r for r in rr if not r['marc']]
        cs = sum(1 for r in nem if set(r['sem']) & {'C', 'S'}); nn = sum(1 for r in nem if r['sem'] == 'N')
        c['gata'] = d['are_comp'] and not c['neh'] and not c['fara'] and not any(x.startswith(c['anc'] + '.') for x in d['rau'])
        v = d['ver'].get(c['anc'])
        st = '<b class="da">GATA DE APROBAT</b>' if c['gata'] else f'{len(c["neh"])} fără hotărâre' + (f', {len(c["fara"])} fapte fără dovadă' if c['fara'] else '')
        w(f'<tr><td><a href="#{e(c["anc"])}">{e(c["anc"])}</a></td><td>{e(c["titlu"])}<br><span class="mic">{("verificat: " + e(v[3]) + ", " + e(v[4])) if v else "<span class=nu>neverificat întreg</span>"}</span></td><td>{len(rr)}</td><td>{sum(1 for r in rr if r["marc"])}</td><td>{cs}</td><td>{nn}</td><td>{c["risc"][0]} cifre, {c["risc"][1]} superl.</td><td>{st}</td></tr>')
    w('</table>')
    for c in d['capitole']:
        v = d['ver'].get(c['anc'])
        w(f'<h2 id="{e(c["anc"])}">{e(c["anc"])} — {e(c["titlu"])}</h2><p class="no">{e(c["titlu_no"])}</p>')
        if v:
            w(f'<p class="mic">Verificat la {e(v[3])}, {e(v[4])}: {e(v[7])}</p>')
        if c['no_altfel'] is not None:
            w('<p class="nu">Paginile RO și NO au altă împărțire în blocuri aici; perechea NO e dedesubt, întreagă.</p>')
        w('<table class="f"><colgroup><col style="width:7.5rem"><col><col style="width:24%"><col style="width:17%"></colgroup><tr><th>Nr.</th><th>Textul (RO, apoi NO)</th><th>Semne și dovezi</th><th>Hotărârea propusă</th></tr>')
        for r in c['randuri']:
            x = d['comp'].get(r['nr']); sch = x and x[3] in ('SCHIMB', 'SCOT')
            tx = f'<span class="vechi">{e(r["ro"])}</span>' if sch else e(r['ro'])
            if x and x[5] != '-':
                tx += f'<div class="nou">{e(x[5])}</div>'
            if r['no']:
                tno = ('(tot blocul) ' if r['no_bloc'] else '') + r['no']
                tx += '<div class="no mic" lang="no">' + (f'<span class="vechi">{e(tno)}</span>' if sch else e(tno)) + (f'<div class="nou">{e(x[6])}</div>' if x and x[6] != '-' else '') + '</div>'
            sm = ''
            if r['marc']:
                a = d['af'].get(r['marc'])
                sm += f'<span class="s m">{e(r["marc"])}</span>' + (f'<span class="mic"> {e(a[1])}' + (f', de reverificat la {e(a[7])}' if a[7] != '-' else '') + '</span><br>' if a else '<b class="nu">NU E ÎN REGISTRU</b>')
            sm += ''.join(f'<span class="s {k}">{n}</span>' for z, k, n in (('C', 'c', 'cifră'), ('S', 'sup', 'superlativ'), ('N', '', 'nume')) if z in r['sem'])
            vechi = d['src'].get(r['marc'], []) if r['marc'] else []
            noi = d['noi'].get(r['nr'], []) + (d['noi'].get(r['marc'], []) if r['marc'] else [])
            def lista(q):
                return '<ul class="mic">' + ''.join(f'<li>{e(s[1])}, {e(s[3])}, {e(s[4])}: <a href="{e(s[2])}">{e(urllib.parse.urlsplit(s[2]).hostname or s[2])}</a>{("<br>" + e(s[5])) if s[5] != "-" else " (fără citat)"}</li>' for s in q) + '</ul>'
            if noi:
                sm += '<div class="mic"><b>Surse noi</b></div>' + lista(noi)
            if vechi:
                sm += f'<details class="mic"><summary>{len(vechi)} dovezi în registru</summary>{lista(vechi)}</details>'
            hp = ''
            if x:
                hp = f'{e(x[2])}<br><b>{e(x[3])}</b>' + ('<br><span class="s g">Grav</span>' if x[4] == 'Grav' else '') + (f'<div class="mic">{e(x[7])}</div>' if x[7] != '-' else '')
            if r['nr'] in c['fara']:
                hp += '<div class="nu mic">fără dovadă cu citat</div>'
            w(f'<tr id="{e(r["nr"])}"' + (' class="t"' if r['titlu'] else '') + f'><td class="nr">{e(r["nr"])}</td><td>{tx}</td><td>{sm}</td><td>{hp}</td></tr>')
        w('</table>')
        if c['no_altfel']:
            w('<details><summary>Textul NO al capitolului</summary>' + ''.join(f'<p lang="no">{e(t)}</p>' for t in c['no_altfel']) + '</details>')
        w(f'<p><b>{"GATA DE APROBAT" if c["gata"] else "Nu e gata de aprobat"}.</b> ' + ('Răspunsul tău, în discuție: „Aprob ' + e(c['anc']) + '”, sau „' + e(c['anc']) + ', fără ' + e(c['anc']) + '.05”.' if c['gata'] else f'{len(c["neh"])} rânduri fără hotărâre; {len(c["fara"])} fapte fără dovadă.') + '</p>')
    w('</body></html>')
    return '\n'.join(o) + '\n'

def lotul(d):
    """Adresele de citit: cele noi, apoi cele din registru ale afirmatiilor documentului; fiecare citat de confruntat."""
    r, vazut = [], set()
    ids = [r_['marc'] for c in d['capitole'] for r_ in c['randuri'] if r_['marc']]
    for s in [s for q in d['noi'].values() for s in q] + [s for i in dict.fromkeys(ids) for s in d['src'].get(i, [])]:
        k = (s[2], s[5])
        if k in vazut or urllib.parse.urlsplit(s[2]).scheme not in ('http', 'https'):
            continue
        vazut.add(k); r.append('\t'.join((re.sub(r'[^a-z0-9-]', '-', s[0].lower()), s[2], s[5])))
    return f'# lot-{d["doc"]}.tsv — scris de fisa.py; se citeste cu citeste-sursa.py --lot\n' + '\n'.join(r) + ('\n' if r else ''), len({k[0] for k in vazut})

def fisa(doc, folder, spune=print):
    if not os.path.isdir(folder):
        raise Oprit(f'lipseste folderul {folder}')
    d = registre(aduna(doc, folder), folder)
    lot, na = lotul(d)
    def scrie(n, t):
        with open(os.path.join(folder, n), 'w', encoding='utf-8') as h:
            h.write(t)
    if not d['are_comp']:
        scrie(f'completari-{doc}.tsv', f'# completari-{doc}.tsv — hotararile propuse, pe randurile fisei (fisa.py)\n{ANTET}\n'
              + ''.join(f'{r["nr"]}\t{r["amp"]}\t{"TITLU" if r["titlu"] else "-"}\t-\t-\t-\t-\t-\n' for c in d['capitole'] for r in c['randuri']))
    scrie(f'fisa-{doc}.html', pagina(d)); scrie(f'lot-{doc}.tsv', lot)
    for c in d['capitole']:
        rr = [r for r in c['randuri'] if not r['titlu']]
        spune(f'  {c["anc"]:<12} {len(rr):>3} randuri, {sum(1 for r in rr if r["marc"]):>2} marcate, {sum(1 for r in rr if not r["marc"] and set(r["sem"]) & {"C", "S"}):>2} nemarcate cu cifra/superlativ, {len(c["neh"]):>3} fara hotarare, {len(c["fara"])} fara dovada' + ('   GATA DE APROBAT' if c['gata'] else ''))
    spune(f'\nfisa: {os.path.join(folder, "fisa-" + doc + ".html")}\nlotul: {na} adrese in lot-{doc}.tsv')
    for x in d['rau']:
        spune('NU SE POTRIVESTE: ' + x)
    return 1 if d['rau'] else 0

def proba():
    global AICI
    vechi, r = AICI, []
    t = tempfile.mkdtemp(prefix='fisa-proba.')
    try:
        s = os.path.join(t, 'norgedan.github.io', 'scripts'); os.makedirs(s); f = os.path.join(t, 'f')
        for n in os.listdir(vechi):
            if n.endswith(('.awk', '.sh')):
                shutil.copy(os.path.join(vechi, n), s)
        def scrie(n, x, unde=s):
            with open(os.path.join(unde, n), 'w', encoding='utf-8') as h:
                h.write(x)
        pag = ('<!DOCTYPE html><html><body><main><section id="cap1"><h2>{0}</h2><!-- <p>ascuns</p> -->'
               '<p>{1} <span data-afirmatie="pod">{2}</span><a class="nd-dov" href="x">↗</a> — {3}.</p><h3>{4}</h3><ul><li>{5}</li></ul></section>'
               '<footer>subsol</footer></main></body></html>')
        ro = pag.format('Titlul', 'Dr. Ion a venit în 5 sate. Cel mai mare e gol &amp; trist.', 'Podul are 120 de metri. E din 1900', 'și vechi', 'Despre pod', 'Iranul a condamnat tineri din Teheran.')
        no = pag.format('Tittel', 'Dr. Ion kom til 5 landsbyer. Den største er tom &amp; trist.', 'Broen er 120 meter. Den er fra 1900', 'og gammel', 'Om broen', 'Iran dømte unge fra Teheran.')
        scrie('ro.html', ro, os.path.dirname(s)); scrie('no.html', no, os.path.dirname(s))
        scrie('documente.tsv', 'd1\tcorpus\tnorgedan.github.io\tro.html\tno.html\tTitlul\tTittel\n')
        scrie('afirmatii.tsv', 'pod\tFAPT\tverificat\tpodul\tcartea\t2026\tnota\t-\n')
        scrie('surse.tsv', 'pod\tP\thttps://a.example/pod\t2026-12-15\tclaude\t«the bridge is 120 m long»\n')
        scrie('capitole-verificate.tsv', '# gol\n')
        AICI = s
        def ruleaza(curat_=True, doc='d1'):
            if curat_:
                shutil.rmtree(f, ignore_errors=True); os.makedirs(f)
            o = []
            try:
                c = fisa(doc, f, o.append)
            except Oprit as x:
                c = 2; o.append(str(x))
            return c, '\n'.join(o)
        c, o = ruleaza(); d = aduna('d1', f); rr = d['capitole'][0]['randuri']
        r.append(('propozitiile taiate corect, abrevierea „Dr.” lasata, marcajul intreg', [x['ro'] for x in rr] ==
                  ['Dr. Ion a venit în 5 sate.', 'Cel mai mare e gol & trist.', 'Podul are 120 de metri. E din 1900', '— și vechi.', 'Despre pod', 'Iranul a condamnat tineri din Teheran.']))
        r.append(('perechea NO, rand cu rand', [x['no'] for x in rr][1] == 'Den største er tom & trist.' and rr[2]['no'].startswith('Broen')))
        r.append(('semnele: cifra, superlativ, nume fara cifra', ('C' in rr[0]['sem'], 'S' in rr[1]['sem'], rr[5]['sem']) == (True, True, 'N')))
        r.append(('semnele: un nume propriu la inceput de propozitie, stiut din alta parte', ('N' in semne('Iranul spânzură tineri.', [], {'Iranul'}), 'N' in semne('Tineri spânzurați.', [], {'Iranul'})) == (True, False)))
        with open(os.path.join(f, 'lot-d1.tsv'), encoding='utf-8') as h:
            r.append(('lotul: adresa si citatul din registru', c == 0 and 'pod\thttps://a.example/pod\t«the bridge is 120 m long»\n' in h.read()))
        comp = [[x['nr'], x['amp'], 'TITLU' if x['titlu'] else 'REFLECTIE', 'BUN', '-', '-', '-', '-'] for x in rr]
        def cu(schimba=None, surse=''):
            shutil.rmtree(f, ignore_errors=True); os.makedirs(f); q = [list(x) for x in comp]
            if schimba:
                schimba(q)
            scrie('completari-d1.tsv', ''.join('\t'.join(x) + '\n' for x in q), f)
            if surse:
                scrie('surse-d1.tsv', surse, f)
            return ruleaza(False)
        c, o = cu(); r.append(('toate hotarate: GATA DE APROBAT', c == 0 and 'GATA DE APROBAT' in o))
        c, o = cu(lambda q: q.pop()); r.append(('un rand fara hotarare: capitolul nu e gata', 'GATA' not in o and '1 fara hotarare' in o))
        def fapt(q): q[0][2] = 'FAPT'
        c, o = cu(fapt); r.append(('un FAPT nemarcat, fara dovada: capitolul nu e gata', 'GATA' not in o and '1 fara dovada' in o))
        c, o = cu(fapt, 'cap1.01\tP\thttps://b.example/\t2026-12-15\tclaude\t«five villages were visited»\n')
        r.append(('acelasi FAPT, cu dovada si citat: gata', c == 0 and 'GATA DE APROBAT' in o))
        def alt(q): q[0][1] = '0000000000'
        c, o = cu(alt); r.append(('textul schimbat dupa completare: spus, iesire 1, nu e gata', c == 1 and 's-a schimbat' in o and 'GATA' not in o))
        def gol(q): q[0][3] = 'SCHIMB'
        c, o = cu(gol); r.append(('SCHIMB fara text nou: spus, iesire 1, nu e gata', c == 1 and 'SCHIMB cere' in o and 'GATA' not in o))
        c, o = cu()
        with open(os.path.join(f, 'completari-d1.tsv'), encoding='utf-8') as h:
            r.append(('completarile existente nu se suprascriu', h.read() == ''.join('\t'.join(x) + '\n' for x in comp)))
        scrie('textcap.awk', '{ exit } END { print "1\\tTitlul\\tTitlul alt text" }')
        c, o = ruleaza(); r.append(('santinela: alt text decat textcap.awk = iesire 2, nimic scris', c == 2 and 'difera de textcap.awk' in o and not os.listdir(f)))
        shutil.copy(os.path.join(vechi, 'textcap.awk'), s)
        c, o = ruleaza(doc='nu-e'); r.append(('un document necunoscut = iesire 2', c == 2))
    finally:
        AICI = vechi; shutil.rmtree(t, ignore_errors=True)
    for n, b in r:
        print(('ok   ' if b else 'PICAT') + ' ' + n)
    rau = sum(not b for _, b in r)
    print(f'{len(r) - rau} din {len(r)} probe ale fisei trecute')
    return 1 if rau or len(r) < 14 else 0

if __name__ == '__main__':
    if sys.argv[1:] == ['--proba']:
        sys.exit(proba())
    if len(sys.argv) != 3 or sys.argv[1].startswith('-'):
        print(__doc__); sys.exit(2)
    try:
        sys.exit(fisa(sys.argv[1], sys.argv[2]))
    except Oprit as x:
        print(f'NU: {x} — fisa nu s-a scris', file=sys.stderr); sys.exit(2)
