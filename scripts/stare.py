#!/usr/bin/env python3
"""stare.py (pas268, Z6) — o singura casa pentru stare: status 3a se scrie din scripts/tinta.tsv.

Pana la pas267, 3a era scrisa de mana langa tinta.tsv: aceleasi puncte, alta gravitate, alta stare, puncte
lipsa.  Acum pagina e doar o fereastra: toate punctele deschise (DE_FACUT, DESCHIS), dupa gravitate (cele UNIT stau sub capul lor, in tinta.tsv), si cele
ACCEPTAT, cu motivul lor.  Ce trebuie spus despre un punct se scrie in tinta.tsv.

  python3 -I -B stare.py --scrie       rescrie sectiunea 3a din status-proiect.html
  python3 -I -B stare.py --verifica    garda ([25]): 3a e chiar cea scrisa din registru; nimic de verificat = eroare
"""
import html, os, re, sys

AICI = os.path.dirname(os.path.abspath(__file__))
STATUS = os.path.join(AICI, '..', 'status-proiect.html')
DESCHISE, ORDINE = ('DE_FACUT', 'DESCHIS'), ('Grav', 'Mediu', 'Usor')


def puncte():
    r = []
    with open(os.path.join(AICI, 'tinta.tsv'), encoding='utf-8') as f:
        for l in f:
            if l.strip() and not l.startswith('#'):
                c = l.rstrip('\n').split('\t')
                if len(c) != 9:
                    sys.exit(f'stare.py: tinta.tsv, „{c[0]}”: {len(c)} coloane in loc de 9')
                r.append(c)
    if not r:
        sys.exit('stare.py: tinta.tsv nu are niciun punct')
    return r


def rand(c, grav):
    t = html.escape(c[1], quote=False) + ('' if c[4] == '-' else ' — ' + html.escape(c[4], quote=False))
    cifre = f' [{c[6]}, tinta {c[7]}]' if c[6] != '-' else ''
    return f'<li><strong>{c[0]}</strong> · ' + (f'<strong>{grav}:</strong> ' if grav else '') + t + cifre + '</li>\n'


def sectiune():
    p = puncte(); desc = [c for c in p if c[3] in DESCHISE]; acc = [c for c in p if c[3] == 'ACCEPTAT']
    for c in desc:
        if c[8] not in ORDINE:
            sys.exit(f'stare.py: „{c[0]}” e deschis, fara gravitate')
    s = '<h2>3a. Puncte deschise — scrise din scripts/tinta.tsv, dupa gravitate</h2>\n'
    s += f'<p>{len(desc)} de puncte: ' + ', '.join(f'{g} {sum(c[8] == g for c in desc)}' for g in ORDINE)
    nu = sum(c[3] == 'UNIT' for c in p)
    s += (f'; sub ele, {nu} de puncte mai mici, fiecare inca de facut' if nu else '')   # pas270: unirea nu e progres
    s += '. Scrise de <code>scripts/stare.py --scrie</code>, verificate de garda [25]; nu se scriu de mana (pas268). Textul lung al punctelor de pana la pas267: jurnal, <code>arhiva/status-pana-la-pas268.html</code>, sectiunea 3a.</p>\n<ul>\n'
    for g in ORDINE:
        s += ''.join(rand(c, g) for c in desc if c[8] == g)
    s += '</ul>\n\n<h3>Acceptate cu motiv</h3>\n<ul>\n' + ''.join(rand(c, '') for c in acc) + '</ul>\n\n'
    return s, len(desc), len(acc)


def main(a):
    if a not in (['--scrie'], ['--verifica']):
        print(__doc__); return 2
    with open(STATUS, encoding='utf-8') as f:
        t = f.read()
    m = re.findall(r'(?ms)^<h2>3a\..*?(?=^<h2>3b\.)', t)
    if len(m) != 1:
        print('PROBLEMA status-proiect.html: sectiunea 3a (de la „<h2>3a.” pana la „<h2>3b.”) nu se gaseste exact o data'); return 1
    s, nd, na = sectiune()
    if a == ['--verifica']:
        if m[0] != s:
            print('PROBLEMA status 3a nu e cea scrisa din tinta.tsv — schimbarea se face in tinta.tsv, apoi: python3 -I -B scripts/stare.py --scrie'); return 1
        print(f'OK status 3a, scrisa din tinta.tsv: {nd} puncte deschise, {na} acceptate cu motiv'); return 0
    with open(STATUS, 'w', encoding='utf-8') as f:
        f.write(t.replace(m[0], s))
    print(f'  status 3a rescrisa: {nd} puncte deschise, {na} acceptate'); return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
