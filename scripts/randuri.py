#!/usr/bin/env python3
"""randuri.py — registrul randurilor: puntea dintre structura si continut (pas252, C99).

  python3 -I -B randuri.py --verifica        ce ruleaza garda, [26]: OK / PROBLEMA / ATENTIE
  python3 -I -B randuri.py --stare [DOC]     starea fiecarui capitol, socotita din randuri
  python3 -I -B randuri.py --scrie           dupa o schimbare de text: aduce registrele la zi; un rand
                                             schimbat sau nou pierde hotararea si devine SCHIMBAT
  python3 -I -B randuri.py --hotaraste COMPLETARI [SURSE] pasNNN cine
                                             trece in registru hotararile unei fise (fisa.py): BUN pe textul
                                             de acum, SCHIMB cand textul nou e chiar in pagina; motivul
                                             „afirmatia ID” = dovada e o afirmatie din registru
  python3 -I -B randuri.py --masina pasNNN   hotaraste ce poate dovedi masina singura: versetele din blocurile
                                             confruntate de [14] si randurile de navigare (pas253)

  python3 -I -B randuri.py --de-verdict [DOC]
                                             randurile care asteapta al doilea cititor, cu RO, NO si dovezile lor,
                                             fara felul si fara hotararea lui Claude: cititorul nu le vede (pas266)
  python3 -I -B randuri.py --verdict FISIER pasNNN cine
                                             trece in verdicte.tsv raspunsurile lui (rand, ro, no, DA|NU, motiv)

Din pas266 (Z1, Z4 si „credem”, aprobate de Bogdan pe 28 dec. 2026; audit-fca-pca-2026-12-28.md):
  Z1      cine hotaraste un rand nu e singur: din pas266, orice rand hotarat de un cititor cere in verdicte.tsv
          un DA pe acelasi text (RO si NO) de la altcineva; un NU opreste.  Fara: versetele, navigarea, masina.
  Z4      o cifra a unei afirmatii, gasita intr-un rand nemarcat, are locul ei in copii.tsv: ACELASI (aceeasi
          afirmatie; daca afirmatia se schimba, copia opreste push-ul) sau ALTUL (alt fapt, cu motiv).  Se cauta
          doar cifrele care spun ceva: cu virgula, sau de la 1.000 in sus, fara ani.
  credem  o judecata (INTERPRETARE) spune „credem” in RO si „Vi mener”/„Vi tror” in NO, sau motivul incepe cu
          „fara credem: ...”.  Cele de dinainte sunt datoria, cu plafon (FARA_CREDEM).

scripts/randuri/DOC.tsv — un rand = o propozitie, cum o numara fisa.py.  Coloane (TAB):
  nr       cap9.12; cap9.00 = titlul capitolului; prag.00 = tot textul dinaintea primului capitol (pas254); cap9.NO = textul NO intreg, cand nu se poate pune
           rand langa rand cu RO
  ro, no   amprentele celor doua texte (sha256, 10 cifre); „-” = nu exista singur
  fel      FAPT ESTIMARE INTERPRETARE CREDINTA REFLECTIE TITLU NO, sau „-” (nehotarat); din pas253 VERSET
           (textul e intr-un bloc de verset, confruntat de [14] cu editia) si NAVIGARE (butoane, numere de capitol)
  dovada   la FAPT si ESTIMARE: id-ul din afirmatii.tsv, sau „rand” (sursele in scripts/surse-randuri.tsv,
           id = DOC#amprenta-ro); din pas253 fiecare cifra a randului e in citat sau in afirmatie, altfel
           „...; motiv: ...” (de ex. o rotunjire); la celelalte „-”, sau „motiv: ...” (obligatoriu daca randul are cifra)
  hotarat  -            nehotarat, dinainte de pas252: doar daca e in randuri/pornire.txt
           SCHIMBAT     text schimbat sau nou, inca nehotarat: opreste push-ul
           pasNNN:cine  hotarat (masina = titlurile fara cifra si afirmatiile marcate, la pornire)
Starea unui capitol nu se scrie nicaieri, se socoteste:
  VERIFICAT      toate randurile hotarate, fiecare FAPT si ESTIMARE cu dovada, si (pas256, aprobat de Bogdan pe
                 25 dec.; pas257) doi cititori masurati: citiri.tsv are o citire a capitolului, cu tot ce s-a pus gasit
  METODA VECHE   trecut verificat in capitole-verificate.tsv inainte de pas252 (lista in pornire.txt)
  NEVERIFICAT    restul
Limite, spuse: masina nu stie daca o fraza e adevarata sau daca NO are acelasi inteles; cere doar ca orice
text schimbat sa fie rehotarat, pe nume.  Din pas276 sunt aici si paginile de prezentare
(prez-*.tsv): cele patru index-uri si README-urile, un rand = un bloc de text (bloc.NNN).
scripts/randuri-iesite.tsv (pas254): cand un capitol ramane cu mai putine randuri, --scrie noteaza ce a iesit;
fara motiv scris, opreste push-ul — un fapt nu dispare in tacere.
scripts/scrieri.tsv (pas275, P36): indreptari de scriere aprobate de Bogdan, cuvant cu cuvant (KAPITTELS -> KAPITLETS).
Un rand al carui text difera de cel din registru DOAR prin aceste cuvinte isi pastreaza starea: nehotarat ramane
nehotarat, hotarat ramane hotarat.  Altfel, o litera redeschidea un capitol NO intreg si il impingea sa fie trecut
„hotarat” fara sa fi fost citit.  Cuvantul vechi nu mai are voie in nicio pagina a limbii lui.  Un cuvant cu alt inceput
sau mai multe cuvinte nu trec.  Din pas276 (P53): „nume: ...” = acelasi nume propriu, o singura forma (Bukarest -> București);
„mii: ...” = aceeasi cifra, alt semn la mii (35.000 -> 35 000).
"""
import collections, hashlib, importlib.util, os, re, subprocess, sys, unicodedata
sys.dont_write_bytecode = True

AICI = os.path.dirname(os.path.abspath(__file__))
DIR = os.path.join(AICI, 'randuri')
PORNIRE = os.path.join(DIR, 'pornire.txt')
STATUS = os.path.join(AICI, '..', 'status-proiect.html')
FELURI = ('FAPT', 'ESTIMARE', 'INTERPRETARE', 'CREDINTA', 'REFLECTIE', 'TITLU', 'NO', 'VERSET', 'NAVIGARE')
NAVIGARE = re.compile(r'(⏹ Stop|🔊 Ascultă( acest capitol)?|Capitol \d+|\d+\.|Legături — citește mai departe)')
CU_DOVADA = ('FAPT', 'ESTIMARE')
Z1_DE_LA = 266        # pas266 (Z1): de la pasul acesta, o hotarare cere si verdictul altcuiva
FARA_CREDEM = 108     # pas266: cate judecati vechi nu spun „credem”; poate doar sa scada
CREDEM = (re.compile(r'\b(cred|credem|socotim|dup[ăa] noi)\b', re.I), re.compile(r'\b(vi (mener|tror)|(mener|tror) vi|etter v[åa]rt syn)\b', re.I))
NUMAR = re.compile(r'(?<![\w:,.])\d{1,3}(?:[. ]\d{3})+(?:,\d+)?(?![\w])|(?<![\w:.,])\d+,\d+|(?<![\w:.,])\d{4,}')
ANTET = '# %s.tsv — registrul randurilor (scripts/randuri.py); se scrie doar cu --scrie si --hotaraste\n# nr\tro\tno\tfel\tdovada\thotarat\n'

s = importlib.util.spec_from_file_location('fisa', os.path.join(AICI, 'fisa.py'))
F = importlib.util.module_from_spec(s); s.loader.exec_module(F)
s = importlib.util.spec_from_file_location('citire', os.path.join(AICI, 'citire.py'))
C = importlib.util.module_from_spec(s); s.loader.exec_module(C)

NOTEXT = {}   # (doc, nr) -> textul NO, umplut de pagina(): pas266

def cheie(ro, no):
    return hashlib.sha256(f'{ro} {no}'.encode()).hexdigest()[:12]

def amp(t):
    return F.amprenta(t) if t else '-'

# pas276 (P49): paginile de prezentare.  Pana azi erau in afara registrului: „130+ zile fara guvern” a stat acolo,
# iar o declaratie falsa pusa de proba in index.html trecea.  Un rand = un bloc de text, plus titlul si descrierea.
PREZ = collections.OrderedDict([('prez-hub', ['norgedan.github.io/index.html']), ('prez-corpus3', ['norgedan.github.io/corpus3/index.html']),
                                ('prez-corpus', ['corpus/index.html']), ('prez-corpus2', ['corpus2/index.html']),
                                ('prez-subsol', []),   # subsolurile celor 38 de documente: nu sunt in niciun capitol
                                ('prez-readme', [r + '/README.md' for r in ('norgedan.github.io', 'corpus', 'corpus2', 'opera', 'limba', 'limba-ro-final')])])
BLOC = 'p li ul ol h1 h2 h3 h4 h5 h6 div section header footer nav main td tr table br button article aside'.replace(' ', '|')
CUVINTE = re.compile(r'(~|peste |over )?\d{1,3}(?:[. \u00a0]\d{3})+(?= (?:de )?(?:cuvinte|ord)\b)')   # le masoara [8]

def documente():
    return [c[0] for c in F.tsv(os.path.join(AICI, 'documente.tsv'), 7)] + list(PREZ)

def prezentare(doc):
    """Blocurile de text ale unei pagini de prezentare; cifra de cuvinte, masurata de [8], e pusa deoparte."""
    r = []
    for c in F.tsv(os.path.join(AICI, 'documente.tsv'), 7) if doc == 'prez-subsol' else ():
        for f in c[3:5]:
            with open(os.path.join(AICI, '..', '..', c[2], f), encoding='utf-8') as h:
                t = h.read()
            i = t.rfind('<footer')
            r += re.split(r'\x01|\u00b7', re.sub(r'<[^>]+>', '', re.sub(rf'</?(?:{BLOC})\b[^>]*>', '\x01', t[i:]))) if i > 0 else []
    for f in PREZ[doc]:
        with open(os.path.join(AICI, '..', '..', f), encoding='utf-8') as h:
            t = h.read()
        if f.endswith('.md'):
            r += [x.strip() for x in t.split('\n')]
        else:
            t = re.sub(r'<!--.*?-->|<(script|style)\b.*?</\1>', ' ', t, flags=re.S)
            r += re.findall(r'<title>(.*?)</title>', t, re.S) + re.findall(r'<meta (?:name="description"|property="og:(?:title|description)") content="([^"]*)"', t)
            b = re.sub(rf'</?(?:{BLOC})\b[^>]*>', '\x01', t[t.find('<body'):])
            r += re.sub(r'<[^>]+>', '', b).split('\x01')
    r = [F.curat(F.html.unescape(x)) for x in r]
    r = [CUVINTE.sub(lambda m: (m[1] or '') + 'N', x) for x in r if len(re.findall(r'\w+', x)) > 2 or re.search(r'\d\S* \w', x)]
    r = list(dict.fromkeys(r))   # etichetele de una-doua cuvinte („RO”, „Citește”) si repetarile nu se numara
    if len(r) < 10:
        raise F.Oprit(f'{doc}: doar {len(r)} blocuri citite — citirea paginii de prezentare s-a stricat')
    return r

def inceput(doc, col):
    """Textul dinaintea primului <h2>: titlul, subtitlul, introducerea (pas254) — un singur rand pe limba."""
    m = [c for c in F.tsv(os.path.join(AICI, 'documente.tsv'), 7) if c[0] == doc][0]
    with open(os.path.join(AICI, '..', '..', m[2], m[col]), encoding='utf-8') as h:
        t = h.read()
    t = re.sub(r'<!--.*?-->|<(script|style)\b.*?</\1>', ' ', t, flags=re.S)
    i, j = t.find('<body'), t.find('<h2')
    if i < 0 or j < i:
        raise F.Oprit(f'{doc}: nu gasesc textul dinaintea primului <h2>')
    return F.curat(F.html.unescape(re.sub(r'<[^>]+>', ' ', t[i:j]))) or '-'

def pagina(doc):
    """Randurile de acum ale documentului: [(cap, nr, ro, no, marcaj, titlu, semne, text)]."""
    if doc in PREZ:
        return [('prag', f'bloc.{i:03}', amp(x), '-', None, False, 'C' if re.search(r'\d', x) else '', x) for i, x in enumerate(prezentare(doc), 1)]
    r = [('prag', 'prag.00', amp(inceput(doc, 3)), amp(inceput(doc, 4)), None, False, '', '(textul dinaintea primului capitol)')]
    for c in F.aduna(doc, '')['capitole']:
        a = c['anc']
        for x in c['randuri']:
            NOTEXT[doc, x['nr']] = x['no']
        NOTEXT[doc, a + '.00'] = c['titlu_no']
        if c['no_altfel'] is not None:
            NOTEXT[doc, a + '.NO'] = ' '.join(c['no_altfel'])
        r.append((a, a + '.00', amp(c['titlu']), amp(c['titlu_no']), None, True, '', c['titlu']))
        for x in c['randuri']:
            r.append((a, x['nr'], amp(x['ro']), amp(x['no']), x['marc'], x['titlu'], x['sem'], x['ro']))
        if c['no_altfel'] is not None:
            r.append((a, a + '.NO', '-', amp(' '.join(c['no_altfel'])), None, False, '', '(textul NO al capitolului)'))
    return r

def versete(doc):
    """Textul RO din blocurile de verset (aceleasi clase ca in [14]), fara spatii."""
    if doc in PREZ:
        return ''
    m = [c for c in F.tsv(os.path.join(AICI, 'documente.tsv'), 7) if c[0] == doc][0]
    with open(os.path.join(AICI, '..', '..', m[2], m[3]), encoding='utf-8') as h:
        t = h.read()
    b = [x[2] for x in re.finditer(r'<blockquote class="([^"]*)"[^>]*>(.*?)</blockquote>', t, re.S) if {'verse', 'hero-verse'} & set(x[1].split())]
    return '\n'.join(F.strans(F.html.unescape(re.sub(r'<[^>]+>', '', x))) for x in b)

def cifre(perechi):
    """[(text, dovezi)] -> cifrele din text care nu sunt in dovezi; cititorul e cifre.awk, ca in [20]."""
    if not perechi:
        return []
    intr = ''.join(f'{t}\t{" ".join(d)}\n' for t, d in ((a, [x.replace("\t", " ") for x in b]) for a, b in perechi))
    prog = '{ cifre($1, A); split("", B); cifre_citat($2, B); l = ""; for (a in A) if (!(a in B)) l = l " " a; print "=" l }'
    o = F.comanda('awk', '-F\t', '-f', os.path.join(AICI, 'cifre.awk'), '-f', PROG(prog), input=intr.encode())
    r = [l[1:].split() for l in o.split('\n') if l.startswith('=')]
    if len(r) != len(perechi):
        raise F.Oprit('cifrele randurilor nu s-au putut citi (cifre.awk)')
    return r

def PROG(p):
    import atexit, tempfile
    h = tempfile.NamedTemporaryFile('w', suffix='.awk', delete=False); h.write(p); h.close()
    atexit.register(lambda: os.path.exists(h.name) and os.unlink(h.name))
    return h.name

def registru(doc):
    return F.tsv(os.path.join(DIR, doc + '.tsv'), 6)

def scrie(cale, t):
    with open(cale + '.nou', 'w', encoding='utf-8') as h:
        h.write(t)
    os.replace(cale + '.nou', cale)

def scrie_registru(doc, rr):
    scrie(os.path.join(DIR, doc + '.tsv'), ANTET % doc + ''.join('\t'.join(x) + '\n' for x in rr))

def schelet(x):
    """Consoanele unui nume, fara semne: Bukarest si București au acelasi schelet (bcrst), Budapest (bdpst) nu (pas276, T413)."""
    x = ''.join(c for c in unicodedata.normalize('NFD', x.lower()) if not unicodedata.combining(c))
    return re.sub(r'[aeiouyj\u00e6\u00f8]', '', x.replace('k', 'c'))

def scrieri():
    """scrieri.tsv -> ({limba: [(vechi, nou)]}, probleme): doar un cuvant, doar litere, acelasi inceput, aprobat de om."""
    d, rau = {'ro': [], 'no': []}, []
    for c in F.tsv(os.path.join(AICI, 'scrieri.tsv'), 6):
        lb, v, n, pas, motiv, cine = c
        de = f'scrieri.tsv, „{v} -> {n}”'
        if lb not in d:
            rau.append(f'{de}: limba „{lb}” nu e ro sau no')
        elif motiv.startswith('nume: '):   # pas276 (P53): acelasi nume propriu, o singura forma
            if not all(re.fullmatch(r'[A-ZȘȚĂÂÎÆØÅ][^\W\d_]{3,}', x) for x in (v, n)) or v == n or schelet(v) != schelet(n):
                rau.append(f'{de}: „nume:” cere doua forme ale aceluiasi nume propriu: un cuvant, aceleasi consoane, in aceeasi ordine')
            elif cine != 'bogdan' or len(motiv.split()) < 4:
                rau.append(f'{de}: un nume il aproba Bogdan, cu motiv (minim 3 cuvinte dupa „nume:”)')
            else:
                d[lb].append((v, n))
        elif motiv.startswith('mii: '):    # pas276 (P53): aceeasi cifra, alt semn la mii
            if not re.fullmatch(r'\d{1,3}(?:[. ]\d{3})+', v) or not re.fullmatch(r'\d{1,3}(?:[. ]\d{3})+', n) or v == n or re.sub(r'[. ]', '', v) != re.sub(r'[. ]', '', n):
                rau.append(f'{de}: „mii:” cere aceeasi cifra, scrisa cu alt semn la mii')
            elif cine != 'bogdan' or len(motiv.split()) < 4:
                rau.append(f'{de}: o scriere a cifrelor o aproba Bogdan, cu motiv (minim 3 cuvinte dupa „mii:”)')
            else:
                d[lb].append((v, n))
        elif not (re.fullmatch(r'[^\W\d_]+', v) and re.fullmatch(r'[^\W\d_]+', n)):
            rau.append(f'{de}: se scrie un singur cuvant, doar cu litere — altceva schimba textul, nu scrierea')
        elif v == n or min(len(v), len(n)) < 5 or v[:3].lower() != n[:3].lower() or abs(len(v) - len(n)) > 2:
            rau.append(f'{de}: nu e o indreptare de scriere (acelasi inceput, minim 5 litere, cel mult 2 in plus sau in minus)')
        elif cine != 'bogdan':
            rau.append(f'{de}: o indreptare de scriere o aproba Bogdan, nu „{cine}”')
        elif not re.fullmatch(r'pas\d+', pas) or len(motiv.split()) < 3:
            rau.append(f'{de}: lipsesc pasul sau motivul (minim 3 cuvinte)')
        else:
            d[lb].append((v, n))
    for l in d.values():
        for v, n in l:
            if any(n == a for a, b in l):
                rau.append(f'scrieri.tsv, „{v} -> {n}”: cuvantul se intoarce la unul vechi — doua indreptari se contrazic')
    return d, rau

def inapoi(t, perechi):
    """Textele posibile dinaintea indreptarilor de scriere.  Pas276: un text putea avea deja forma buna in alt loc
    („București” si „Bucuresti” in acelasi capitol), deci fiecare aparitie a formei noi se incearca pe rand."""
    import itertools
    loc = []
    for n in dict.fromkeys(b for _, b in perechi):
        alt = [n] + [a for a, b in perechi if b == n]
        loc += [(m.start(), m.end(), alt) for m in re.finditer(rf'(?<![\w.]){re.escape(n)}(?!\w)', t)]
    loc.sort(); nr = 1
    for x in loc:
        nr *= len(x[2])
    if nr > 20000:   # prea multe: doar inlocuirea tuturor, ca la pas275
        for v, n in perechi:
            t = re.sub(rf'\b{re.escape(n)}\b', v, t)
        return [t]
    r = []
    for alese in itertools.product(*[x[2][::-1] for x in loc]):
        o, k = [], 0
        for (a, b, _), w in zip(loc, alese):
            o += [t[k:a], w]; k = b
        r.append(''.join(o) + t[k:])
    return r

def dinainte(doc, n, text, sd):
    """[(amprenta RO, amprenta NO)] inainte de indreptarile de scriere: toate variantele."""
    if n == 'prag.00':
        a, b = inceput(doc, 3), inceput(doc, 4)
    else:
        a, b = '-' if n.endswith('.NO') else text, NOTEXT.get((doc, n), '-')
    x, y = (['-'] if not t or t == '-' else [amp(z) for z in inapoi(t, l)] for t, l in ((a, sd['ro']), (b, sd['no'])))
    return [(i, j) for i in x for j in y]

def pornire():
    k, v = set(), set()
    with open(PORNIRE, encoding='utf-8') as h:
        for l in h:
            l = l.strip()
            if l.startswith('V '):
                v.add(l[2:])
            elif l and not l.startswith('#'):
                k.add(l)
    if not k or not v:
        raise F.Oprit('randuri/pornire.txt e gol — nu se stie ce era nehotarat la pas252')
    return k, v

def surse_randuri():
    d = collections.defaultdict(list)
    for c in F.tsv(os.path.join(AICI, 'surse-randuri.tsv'), 6):
        d[c[0]].append(c)
    return d

def domeniu(u):
    p = u.split('/')[2].split('.')
    return '.'.join(p[-3:] if len(p) > 2 and len(p[-2]) <= 3 and len(p[-1]) == 2 else p[-2:])

def dovada_buna(fel, dov, id_rand, af, sr):
    """'' daca dovada ajunge; altfel, ce lipseste.  Aceeasi regula ca in [20]."""
    dov = dov.split('; motiv: ')[0]
    if dov == 'rand':
        x = sr.get(id_rand, [])
        for c in x:
            if c[1] not in ('P', 'S', 'T') or not re.match(r'https://[^ ]+\.[^ ]+', c[2]) or not re.fullmatch(r'20\d\d-[01]\d-[0-3]\d', c[3]) \
               or not re.fullmatch(r'«.*»', c[5]) or len(c[5].split()) < 4:
                return f'surse-randuri.tsv, „{id_rand}”: rand stricat (nivel P, S, T; https; data; citat intre « », minim 4 cuvinte)'
        p = any(c[1] == 'P' for c in x); d = {domeniu(c[2]) for c in x if c[1] == 'S'}
        if p or len(d) >= (2 if fel == 'FAPT' else 1):
            return ''
        return 'fara dovada destula in surse-randuri.tsv (FAPT: o sursa P sau doua S diferite; ESTIMARE: una)'
    if dov not in af:
        return f'fara dovada („{dov}” nu e in afirmatii.tsv)'
    if af[dov][2] != 'verificat':
        return f'dovada „{dov}” nu e verificata'
    if af[dov][1] != fel:
        return f'e {fel}, dar afirmatia „{dov}” are eticheta {af[dov][1]} in afirmatii.tsv — eticheta se schimba in amandoua, cu --hotaraste'
    return ''

def cifre_grele(t):
    """Cifrele care spun ceva (Z4): cu virgula sau de la 1.000 in sus; anii nu."""
    r = set()
    for m in NUMAR.finditer(t.replace('\u00a0', ' ')):
        x = re.sub(r'[. ]', '', m[0])
        if ',' in x or (int(x) >= 1000 and not re.fullmatch(r'(1\d|20)\d\d', m[0])):
            r.add(x)
    return r

def pas_nr(hot):
    m = re.match(r'pas(\d+)', hot)
    return int(m[1]) if m else 0

def cere_verdict(fel, hot):
    return pas_nr(hot) >= Z1_DE_LA and not hot.endswith((':masina', ':bogdan')) and fel not in ('VERSET', 'NAVIGARE')

def verdicte():
    """{(ro, no): [(verdict, cine)]} — ce au spus ceilalti cititori despre un text."""
    d = collections.defaultdict(list)
    for c in F.tsv(os.path.join(AICI, 'verdicte.tsv'), 7):
        if c[3] not in ('DA', 'NU') or not re.fullmatch(r'pas\d+[a-z]?', c[4]) or not re.fullmatch(r'[a-z0-9-]+', c[5]) or (c[3] == 'NU' and len(c[6].split()) < 3):
            raise F.Oprit(f'verdicte.tsv, „{c[0]}”: rand stricat (DA sau NU; pasNNN; cititorul; la NU motivul, minim 3 cuvinte)')
        d[c[1], c[2]].append((c[3], c[5]))
    return d

def alt_model():
    """Cititorii care dau alt fel de ochi decat cel care scrie (pas269, P11 si P18): om, sau alt model decat „claude”."""
    c = {x[0]: x for x in F.tsv(os.path.join(AICI, 'cititori.tsv'), 4)}
    if 'claude' not in c:
        raise F.Oprit('cititori.tsv: lipseste „claude” — nu se stie cu ce model se scrie')
    return {k for k, x in c.items() if x[1] == 'om' or (x[2] != c['claude'][2] and not x[2].startswith('acelasi model'))}

def copiile(texte, marcate):
    """Z4: cifrele afirmatiilor, gasite in randuri nemarcate, confruntate cu copii.tsv."""
    rau, nr = [], collections.Counter()
    cui = collections.defaultdict(set); are = collections.defaultdict(set)
    for i, t in marcate:
        for x in cifre_grele(t):
            cui[x].add(i); are[i].add(x)
    if not cui:
        return ['[Z4] nicio cifra citita din afirmatiile marcate — copiile nemarcate nu s-au verificat'], nr
    reg = {}
    for c in F.tsv(os.path.join(AICI, 'copii.tsv'), 6):
        nume = f'copii.tsv, „{c[0]}#{c[1]}”, {c[2]}'
        if (c[0], c[1], c[2]) in reg:
            rau.append(f'{nume}: de doua ori')
        if c[3] not in ('ACELASI', 'ALTUL') or (c[3] == 'ACELASI') != (c[4] != '-') or (c[3] == 'ALTUL' and len(c[5].split()) < 3):
            rau.append(f'{nume}: ACELASI cu id-ul afirmatiei, sau ALTUL cu „-” si motiv (minim 3 cuvinte)')
        reg[c[0], c[1], c[2]] = c
    vazut = set()
    for doc, n, ro, text in texte:
        for x in sorted(cifre_grele(text)):
            k = (doc, ro, x); c = reg.get(k)
            if c:
                vazut.add(k)
                if c[3] == 'ACELASI':
                    nr['acelasi'] += 1
                    if x not in are[c[4]]:
                        rau.append(f'{doc}#{n}: spune {x} ca „{c[4]}”, dar afirmatia nu mai spune cifra asta — copia a ramas in urma: „{text[:70]}”')
                else:
                    nr['altul'] += 1
            elif x in cui:
                rau.append(f'{doc}#{n}: cifra {x} e si in afirmatia „{", ".join(sorted(cui[x]))}”, dar aici e nemarcata — acelasi fapt? marcaj sau ACELASI in copii.tsv; altul? ALTUL, cu motiv: „{text[:70]}”')
    for k in sorted(set(reg) - vazut):
        rau.append(f'copii.tsv: „{k[0]}#{k[1]}”, {k[2]} nu mai e in pagina — scoate randul')
    return rau, nr

def citeste():
    """Tot sistemul: pagini, registre, probleme, starile capitolelor."""
    rau, stari, nr = [], collections.OrderedDict(), collections.Counter()
    k0, vechi = pornire()
    af = {c[0]: c for c in F.tsv(os.path.join(AICI, 'afirmatii.tsv'), 8)}
    sr = surse_randuri(); folosite = set(); decitit = []
    citate = collections.defaultdict(list)
    for c in F.tsv(os.path.join(AICI, 'surse.tsv'), 6):
        citate[c[0]].append(c[5])
    vd = verdicte(); altii = alt_model(); textele = set(); nemarcate, marcate = [], []   # pas266: Z1, Z4
    sd, l = scrieri(); rau += l   # pas275
    docs = documente()
    pe_disc = {f[:-4] for f in os.listdir(DIR) if f.endswith('.tsv')}
    for d in sorted(pe_disc - set(docs)):
        rau.append(f'randuri/{d}.tsv nu e al unui document din documente.tsv')
    for doc in docs:
        if doc not in pe_disc:
            rau.append(f'lipseste scripts/randuri/{doc}.tsv — documentul nu are registrul randurilor'); continue
        pg, rg = pagina(doc), registru(doc)
        vs = versete(doc); vazut = set()
        for c in rg:
            if c[0] in vazut:
                rau.append(f'{doc}#{c[0]}: de doua ori in registru')
            vazut.add(c[0])
        r = {c[0]: c for c in rg}
        for n in sorted(vazut - {x[1] for x in pg}):
            rau.append(f'{doc}#{n}: in registru, dar nu mai e in pagina — randuri.py --scrie')
        for cap, n, ro, no, marc, titlu, sem, text in pg:
            nume = f'{doc}#{n}'; nr['randuri'] += 1; textele.add((ro, no))
            if marc:
                marcate.append((marc, text))
            elif not n.endswith(('.NO', '.00')) and r.get(n, [''] * 4)[3] != 'VERSET':
                nemarcate.append((doc, n, ro, text))
            for lb, t in (('ro', inceput(doc, 3) if n == 'prag.00' else text), ('no', inceput(doc, 4) if n == 'prag.00' else NOTEXT.get((doc, n)) or '')):
                for v, nou in sd[lb]:
                    if re.search(rf'(?<![\w.]){re.escape(v)}(?!\w)', t):
                        rau.append(f'{nume}: „{v}” e inca in pagina — scrieri.tsv spune „{nou}”')
            st = [0, 0] if cap == 'prag' else stari.setdefault((doc, cap), [0, 0])
            st[0] += 1
            if n not in r:
                rau.append(f'{nume}: rand nou in pagina, fara hotarare — randuri.py --scrie, apoi --hotaraste: „{text[:70]}”'); continue
            _, rro, rno, fel, dov, hot = r[n]
            if rro != ro or rno != no:
                ce = ' si '.join(l for l, a, b in (('RO', rro, ro), ('NO', rno, no)) if a != b)
                rau.append(f'{nume}: textul {ce} nu mai e cel din registru — randuri.py --scrie, apoi --hotaraste: „{text[:70]}”'); continue
            if hot == 'SCHIMBAT':
                rau.append(f'{nume}: schimbat, inca nehotarat — ce e (fapt, estimare, interpretare...) si ce dovada are; --hotaraste: „{text[:70]}”'); continue
            if hot == '-':
                nr['nehotarate'] += 1
                if cheie(ro, no) not in k0 and not any(cheie(*x) in k0 for x in dinainte(doc, n, text, sd)):
                    rau.append(f'{nume}: trecut nehotarat („-”), dar textul acesta nu era in pagina la pas252 — un text nou se hotaraste')
                if fel != '-':
                    rau.append(f'{nume}: are fel ({fel}), dar nicio hotarare')
                continue
            if not re.fullmatch(r'pas\d+[a-z]?:[a-z]+', hot) or fel not in FELURI:
                rau.append(f'{nume}: fel „{fel}” sau hotarare „{hot}” necunoscute'); continue
            if marc and dov != marc:
                rau.append(f'{nume}: in pagina e afirmatia „{marc}”, in registru „{dov}”'); continue
            if (fel == 'NO') != n.endswith('.NO'):
                rau.append(f'{nume}: felul NO e doar pentru randurile .NO'); continue
            if fel in CU_DOVADA:
                idr = f'{doc}#{ro}'
                baza, _, mot = dov.partition('; motiv: ')
                if baza == 'rand':
                    folosite.add(idr)
                m = dovada_buna(fel, dov, idr, af, sr)
                if m:
                    rau.append(f'{nume}: {m}'); continue
                if not marc and len(mot.split()) < 3:   # randurile marcate le confrunta [20]
                    decitit.append((nume, text, [c[5] for c in sr[idr]] if baza == 'rand' else [af[baza][3]] + citate[baza]))
            elif fel == 'VERSET':
                if len(F.strans(text)) < 8 or F.strans(text) not in vs:
                    rau.append(f'{nume}: trecut VERSET, dar nu e intr-un bloc de verset confruntat de [14]: „{text[:70]}”'); continue
            elif fel == 'NAVIGARE':
                if not NAVIGARE.fullmatch(text):
                    rau.append(f'{nume}: trecut NAVIGARE, dar e text: „{text[:70]}”'); continue
            elif marc:
                if af.get(marc, ['', ''])[1] != fel:
                    rau.append(f'{nume}: e {fel}, dar afirmatia „{marc}” are eticheta {af.get(marc, ["", "?"])[1]} in afirmatii.tsv'); continue
            elif 'C' in sem and fel != 'NO' and len(dov.split()) < 4:
                rau.append(f'{nume}: are o cifra, dar e trecut {fel} fara motiv („motiv: ...”, minim 3 cuvinte): „{text[:70]}”'); continue
            if cere_verdict(fel, hot):   # Z1
                q = [(a, b) for k in [(ro, no)] + (dinainte(doc, n, text, sd) if (ro, no) not in vd else []) for a, b in vd.get(k, []) if b != hot.split(':')[1]]
                nu = [b for a, b in q if a == 'NU']
                if nu:
                    rau.append(f'{nume}: „{nu[0]}” a spus NU pe textul acesta (verdicte.tsv) — textul se indreapta, nu verdictul: „{text[:70]}”'); continue
                if not q:
                    rau.append(f'{nume}: hotarat doar de „{hot.split(":")[1]}” — cine scrie nu hotaraste singur; al doilea cititor: --de-verdict, apoi --verdict: „{text[:70]}”'); continue
                if pas_nr(hot) >= 269 and not any(a == 'DA' and b in altii for a, b in q):
                    rau.append(f'{nume}: DA doar de la cititori cu acelasi model ca cel care scrie — cere si unul cu alt model sau un om (cititori.tsv, regula 6): „{text[:70]}”'); continue
                nr['verdicte'] += 1
            if fel == 'INTERPRETARE' and not (CREDEM[0].search(text) and (no == '-' or CREDEM[1].search(NOTEXT.get((doc, n), '')))):
                if not CREDEM[0].search(text) and pas_nr(hot) < Z1_DE_LA:
                    nr['fara_credem'] += 1
                elif pas_nr(hot) >= Z1_DE_LA and not re.match(r'motiv: f[aă]r[aă] credem: \S+ \S+ \S+', dov):
                    rau.append(f'{nume}: judecata noastra, dar fara „credem” in RO sau „Vi mener” in NO (regula 3) — sau motiv: „fara credem: ...”: „{text[:70]}”'); continue
            nr['hotarate'] += 1; st[1] += 1
            nr['masina'] += hot.endswith(':masina')
    for (nume, text, _), l in zip(decitit, cifre([(t, d) for _, t, d in decitit])):
        if l:
            rau.append(f'{nume}: cifra {" ".join(sorted(l))} nu e in dovada randului — alta dovada, sau „; motiv: ...”: „{text[:70]}”')
    l, n4 = copiile(nemarcate, marcate)
    rau += l; nr.update(n4)
    if nr['fara_credem'] > FARA_CREDEM:
        rau.append(f'judecatile fara „credem” au crescut: {nr["fara_credem"]}, plafonul e {FARA_CREDEM} (FARA_CREDEM, in randuri.py)')
    for k in sorted(set(vd) - textele):
        nr['verdicte_vechi'] += 1   # pas269: textul s-a indreptat; verdictul ramane (registrul doar creste)
    for c in F.tsv(os.path.join(AICI, 'randuri-iesite.tsv'), 6):
        if len(c[5].split()) < 3:
            rau.append(f'{c[0]}#{c[1]}: rand sters din pagina, fara motiv in randuri-iesite.tsv (minim 3 cuvinte)')
    for i in sorted(set(sr) - folosite):
        rau.append(f'surse-randuri.tsv: „{i}” nu e dovada niciunui rand')
    if not nr['randuri']:
        rau.append('niciun rand citit din pagini — registrul nu a verificat nimic')
    cv = F.tsv(os.path.join(AICI, 'capitole-verificate.tsv'), 8)
    decl = {(c[0], c[1]) for c in cv}
    # pas256: cap7 a fost declarat verificat inainte de al doilea cititor, care i-a gasit apoi o greseala grava
    # pas257: doi cititori masurati, din registrul lor (citiri.tsv), nu dintr-o nota scrisa de mana
    doi = C.cititi()
    for k, (n, h) in stari.items():
        nume = '#'.join(k)
        stari[k] = 'VERIFICAT' if n == h and k in doi else 'METODA VECHE' if k in decl and nume in vechi else 'NEVERIFICAT'
        if k in decl and stari[k] == 'NEVERIFICAT':
            rau.append(f'{nume}: trecut verificat in capitole-verificate.tsv, dar ' + (f'{n - h} din {n} randuri nu sunt hotarate' if n > h else 'nu l-au citit doi cititori care impreuna sa gaseasca tot ce s-a pus (citiri.tsv), cu constatarile indreptate (tinta.tsv), pe textul de azi (citiri-texte.tsv)') + ' — starea se socoteste, nu se declara')
    nr['afirmatii'] = len(af)
    return rau, stari, nr

def mie(n):
    return f'{n:,}'.replace(',', '.')

def fraza(stari, nr):
    c = collections.Counter(stari.values())
    return (f'{mie(nr["randuri"])} rânduri: {mie(nr["hotarate"])} hotărâte (din ele {mie(nr["masina"])} de mașină: titluri, afirmații marcate, versete, navigare), {mie(nr["nehotarate"])} nehotărâte. '
            f'{len(stari)} capitole: {c["VERIFICAT"]} verificate rând cu rând, {c["METODA VECHE"]} după metoda veche, {c["NEVERIFICAT"]} neverificate. '
            f'{nr["afirmatii"]} de afirmații marcate.')

LINIE = re.compile(r'(<p id="stare-socotita">)(.*?)(</p>)', re.S)

def la_status(stari, nr, scriu):
    """Statusul spune starea socotita, nu una scrisa de mana (S-10); la fel V8 din tinta.tsv."""
    rau = []
    with open(STATUS, encoding='utf-8') as h:
        t = h.read()
    m = LINIE.findall(t)
    if len(m) != 1:
        return ['status-proiect.html: lipseste randul <p id="stare-socotita"> — starea ar fi iar scrisa de mana']
    f = fraza(stari, nr)
    if m[0][1] != f:
        if scriu:
            scrie(STATUS, LINIE.sub(lambda x: x[1] + f + x[3], t))
        else:
            rau.append('status-proiect.html: starea socotita a ramas in urma — randuri.py --scrie')
    ne = str(sum(v == 'NEVERIFICAT' for v in stari.values()))
    cale = os.path.join(AICI, 'tinta.tsv')
    with open(cale, encoding='utf-8') as h:
        L = h.read().split('\n')
    v8 = [i for i, l in enumerate(L) if l.startswith('V8\t')]
    if len(v8) != 1:
        return rau + ['tinta.tsv: lipseste randul V8 (capitole neverificate)']
    c = L[v8[0]].split('\t')
    if len(c) == 9 and c[6] != ne:
        if scriu:
            c[6] = ne; L[v8[0]] = '\t'.join(c); scrie(cale, '\n'.join(L))
            # pas268: 3a se scrie din tinta.tsv, deci si dupa V8 (prins de T130, T140-T142)
            if subprocess.run([sys.executable, '-I', '-B', os.path.join(AICI, 'stare.py'), '--scrie'], stdout=subprocess.DEVNULL).returncode:
                raise F.Oprit('stare.py --scrie a esuat dupa V8')
        else:
            rau.append(f'tinta.tsv, „V8”: acum = {c[6]}, masurat {ne} — randuri.py --scrie')
    return rau

def verifica():
    rau, stari, nr = citeste()
    rau += la_status(stari, nr, False)
    for l in rau[:40]:
        print('  PROBLEMA ' + l)
    if len(rau) > 40:
        print(f'  PROBLEMA si inca {len(rau) - 40} randuri ca acestea')
    if rau:
        return
    c = collections.Counter(stari.values())
    print(f'  OK       {nr["randuri"]} randuri RO si NO, fiecare cu textul din registru; {nr["hotarate"]} hotarate, fiecare FAPT si ESTIMARE dintre ele cu dovada')
    print(f'  OK       starea capitolelor, socotita: VERIFICAT {c["VERIFICAT"]}, METODA VECHE {c["METODA VECHE"]}, NEVERIFICAT {c["NEVERIFICAT"]}; statusul si V8 spun la fel')
    print(f'  OK       copii.tsv: {nr["acelasi"]} cifre repetate nemarcat spun acelasi lucru ca afirmatia lor, {nr["altul"]} sunt alt fapt (Z4)')
    print(f'  OK       verdicte.tsv: {nr["verdicte"]} randuri hotarate din pas{Z1_DE_LA}, fiecare cu DA de la alt cititor decat cel care a hotarat (Z1)')
    if nr['fara_credem']:
        print(f'  ATENTIE  {nr["fara_credem"]} judecati vechi fara „credem” (datoria, plafon {FARA_CREDEM}; scade, nu creste)')
    if nr['nehotarate']:
        print(f'  ATENTIE  {nr["nehotarate"]} randuri nehotarate, dinainte de pas252 (datoria; un text nou sau schimbat nu poate intra aici)')

def la_zi():
    sch = sco = scr = 0
    sd, l = scrieri()
    if l:
        raise F.Oprit(l[0])
    for doc in documente():
        cale = os.path.join(DIR, doc + '.tsv')
        if not os.path.exists(cale):
            raise F.Oprit(f'lipseste scripts/randuri/{doc}.tsv; un registru pierdut se ia din git, nu se face din nou')
        rg = registru(doc); vechi = collections.defaultdict(list)
        for c in rg:
            vechi[c[1], c[2]].append(c)
        nou = []
        for cap, n, ro, no, marc, titlu, sem, text in pagina(doc):
            l = vechi[ro, no]
            # intai randul cu acelasi nume, apoi primul cu acelasi text (randurile de dupa o inserare se muta)
            v = next((c for c in l if c[0] == n), l[0] if l else None)
            if not v:   # pas275 (P36): acelasi text, cu o indreptare de scriere aprobata — starea ramane
                for k in dinainte(doc, n, text, sd):
                    l = vechi.get(k, [])
                    v = next((c for c in l if c[0] == n), None)
                    if v:
                        break
                if v:
                    l.remove(v); nou.append([n, ro, no] + v[3:]); scr += 1
                    print(f'  scriere:  {doc}#{n}  doar cuvinte din scrieri.tsv; starea ramane ({v[5]})'); continue
            if v:
                l.remove(v); nou.append([n] + v[1:])
            else:
                nou.append([n, ro, no, '-', marc or '-', 'SCHIMBAT']); sch += 1
                print(f'  schimbat: {doc}#{n}  „{text[:90]}”')
        nv, nn = (collections.Counter(c[0].rsplit('.', 1)[0] for c in x if not c[0].endswith(('.00', '.NO'))) for x in (rg, nou))
        for l in vechi.values():
            for c in l:
                k = c[0].rsplit('.', 1)[0]
                if nv[k] > nn[k] and not c[0].endswith(('.00', '.NO')):
                    with open(os.path.join(AICI, 'randuri-iesite.tsv'), 'a', encoding='utf-8') as h:
                        h.write('\t'.join([doc, c[0], c[1], c[2], c[3], '-']) + '\n')
                sco += 1; print(f'  iesit:    {doc}#{c[0]}  ({c[3]}, {c[5]})')
        if nou != rg:
            scrie_registru(doc, nou)
    rau, stari, nr = citeste()
    la_status(stari, nr, True)
    print(f'  registrele la zi: {sch} randuri schimbate sau noi (de hotarat), {scr} doar cu scrierea indreptata, {sco} iesite.  Citeste diferenta: git diff scripts/randuri')

def hotaraste(a):
    if len(a) not in (3, 4) or not re.fullmatch(r'pas\d+[a-z]?', a[-2]) or not re.fullmatch(r'[a-z]+', a[-1]) or a[-1] == 'masina':
        raise F.Oprit('utilizare: randuri.py --hotaraste COMPLETARI [SURSE] pasNNN cine')
    m = re.fullmatch(r'completari-(.+)\.tsv', os.path.basename(a[0]))
    if not m or m[1] not in documente():
        raise F.Oprit('fisierul se numeste completari-DOC.tsv, cu DOC din documente.tsv')
    doc, hot = m[1], f'{a[-2]}:{a[-1]}'
    noi = collections.defaultdict(list)
    if len(a) == 4:
        for c in F.tsv(a[1], 6):
            noi[c[0]].append(c)
    pg = {x[1]: x for x in pagina(doc)}; dupa = collections.defaultdict(list)
    for x in pg.values():
        dupa[x[2]].append(x)
    rg = registru(doc); r = {c[0]: c for c in rg}
    af = {c[0]: c for c in F.tsv(os.path.join(AICI, 'afirmatii.tsv'), 8)}
    sr = surse_randuri(); ad, bune, nu, scos, la_fel = [], 0, [], 0, 0
    for c in F.tsv(a[0], 8):
        n, amprenta, fel, h, _, tro, _, motiv = c
        if fel == '-' or h == '-':
            continue
        if h == 'SCOT':
            scos += 1; continue
        # textul hotarat trebuie sa fie chiar cel din pagina: BUN = amprenta fisei, SCHIMB = textul nou
        if n.endswith('.NO'):
            x = pg.get(n); bun = x and x[3] == amprenta
        else:
            vrem = amprenta if h == 'BUN' else F.amprenta(F.curat(tro))
            x = pg.get(n)
            if not (x and x[2] == vrem):
                x = dupa[vrem][0] if len(dupa.get(vrem, [])) == 1 else None
            bun = bool(x)
        if not bun:
            nu.append(f'{n}: textul s-a schimbat de la hotarare (sau e de mai multe ori in pagina)'); continue
        _, nn, ro, no, marc, _, sem, text = x
        if nn not in r or (r[nn][1], r[nn][2]) != (ro, no):
            raise F.Oprit(f'{doc}#{nn}: registrul nu e la zi cu pagina — intai --scrie')
        mot = '-' if motiv == '-' else 'motiv: ' + re.sub(r'^motiv: ', '', motiv)
        ss = noi.get(n, []); ma = re.fullmatch(r'afirmatia ([a-z0-9-]+)(?:; (.+))?', motiv)
        if marc:
            dov = marc
        elif fel in CU_DOVADA and ma:
            dov = ma[1] + (f'; motiv: {ma[2]}' if ma[2] else '')
        elif fel in CU_DOVADA:
            dov = 'rand'; idr = f'{doc}#{ro}'; dinainte = sr.get(idr)
            if ss:
                sr[idr] = [[idr] + s_[1:] for s_ in ss]
        else:
            dov = mot
        if fel in CU_DOVADA:
            p = dovada_buna(fel, dov, f'{doc}#{ro}', af, sr)
            baza = dov.split(';')[0]
            if not p and not marc and '; motiv: ' not in dov:
                l = cifre([(text, [s_[5] for s_ in sr[f'{doc}#{ro}']] if baza == 'rand' else [af[baza][3]] + [s_[5] for s_ in F.tsv(os.path.join(AICI, 'surse.tsv'), 6) if s_[0] == baza])])[0]
                p = f'cifra {" ".join(sorted(l))} nu e in dovada randului' if l else ''
            if p:
                if dov == 'rand':   # o hotarare neprimita nu lasa surse in urma ei
                    sr.pop(idr, None)
                    if dinainte:
                        sr[idr] = dinainte
                nu.append(f'{n}: {p}'); continue
            if dov == 'rand' and ss:
                ad.append(f'{doc}#{ro}')
        elif not marc and 'C' in sem and len(dov.split()) < 4:
            nu.append(f'{n}: are o cifra, dar e trecut {fel} fara motiv'); continue
        if r[nn][3:5] == [fel, dov] and r[nn][5] not in ('-', 'SCHIMBAT') and not ss:
            la_fel += 1; continue   # pas254 (I16): aceeasi hotarare nu primeste data de azi
        r[nn][3:] = [fel, dov, hot]; bune += 1
    if la_fel:
        print(f'  {la_fel} hotarari erau deja in registru, la fel: raman cu data si numele lor')
    if not bune:
        for l in nu[:20]:
            print('  NU: ' + l)
        raise F.Oprit('nicio hotarare trecuta in registru')
    if ad:
        cale = os.path.join(AICI, 'surse-randuri.tsv')
        with open(cale, encoding='utf-8') as h:
            cap = ''.join(l for l in h if l.startswith('#'))
        scrie(cale, cap + ''.join('\t'.join(c) + '\n' for i in sorted(sr) for c in sr[i]))
    scrie_registru(doc, rg)
    rau, stari, nr = citeste(); la_status(stari, nr, True)
    for l in nu:
        print('  NU: ' + l)
    print(f'  {doc}: {bune} randuri hotarate ({hot}), {len(nu)} neprimite, {scos} trecute la scos')
    return 1 if nu else 0

def masina(pas):
    tot = collections.Counter()
    for doc in documente():
        rg = registru(doc); r = {c[0]: c for c in rg}; vs = versete(doc); n0 = sum(tot.values())
        for cap, n, ro, no, marc, titlu, sem, text in pagina(doc):
            c = r.get(n)
            if not c or c[1:3] != [ro, no] or c[5] != '-' or n.endswith('.NO'):
                continue
            fel = 'NAVIGARE' if NAVIGARE.fullmatch(text) else 'VERSET' if len(F.strans(text)) >= 15 and F.strans(text) in vs else None
            if fel:
                c[3:] = [fel, '-', pas + ':masina']; tot[fel] += 1
        if sum(tot.values()) > n0:
            scrie_registru(doc, rg)
    rau, stari, nr = citeste(); la_status(stari, nr, True)
    print('  hotarate de masina: ' + (', '.join(f'{k} {v}' for k, v in sorted(tot.items())) or 'nimic'))

CUM_SE_CITESTE = """# Pentru al doilea cititor (nu stie ce s-a hotarat; nu citeste alte fisiere).  La fiecare rand: DA sau NU, cu motiv.
# NU daca: faptul nu are dovada ori dovada il contrazice; difera o cifra, un an, un autor, un domeniu; un superlativ
# sau un absolut nu e sustinut; faptul e depasit; o judecata nu spune „credem” / „Vi mener”; RO si NO nu spun la fel.
# NU si daca o precizare din dovada (o margine, o rezerva, cine spune) LIPSESTE din text: pe 30 dec. 2026 doi cititori
# au vazut lipsa si au spus totusi DA.  Un detaliu secundar neaparut in citat, dar necontrazis: DA, cu observatie.
# Casetele „Norsk perspektiv” sunt doar in NO, cu voie (paritate-ok.txt): se judeca ce spun, nu ca lipsesc din RO.
# Un singur cititor judeca randul intreg: dovada SI limba; munca nu se imparte (pas276: impartita, unul din doi rata).
# VECINE = randurile de langa el, ca un titlu sa fie judecat dupa ce scrie sub el (Q19).  Randurile .NO: se cere doar ca
# NO sa spuna la fel ca RO; dovezile sunt la randurile RO.  Randurile prez-: blocuri dintr-o pagina intr-o singura limba.
# Raspunsul, TAB, 5 coloane: rand (doc#nr), amprenta RO, amprenta NO, DA sau NU, motiv.
"""


def de_verdict(doc=None):
    """Randurile fara al doilea cititor: text si dovezi, fara ce a hotarat Claude (cititorul ramane orb)."""
    vd = verdicte(); sr = surse_randuri(); src = collections.defaultdict(list); n = 0
    for c in F.tsv(os.path.join(AICI, 'surse.tsv'), 6):
        src[c[0]].append(c)
    for d in documente():
        if doc not in (None, d):
            continue
        r = {c[0]: c for c in registru(d)}; intreg = collections.defaultdict(list)
        pg = pagina(d)
        for k, (cap, nn, ro, no, marc, titlu, sem, text) in enumerate(pg):
            if not nn.endswith('.NO'):
                intreg[cap].append(text)
            c = r.get(nn)
            if not c or c[1:3] != [ro, no] or not cere_verdict(c[3], c[5]) or any(b != c[5].split(':')[1] for _, b in vd.get((ro, no), [])):
                continue
            if not n:
                print(CUM_SE_CITESTE)
            n += 1; baza = c[4].split('; motiv: ')[0]
            print(f'### {d}#{nn}\t{ro}\t{no}')
            prag = nn == 'prag.00'
            print(('TEXT (o singura limba, RO sau NO): ' if d in PREZ else 'RO: ') + (inceput(d, 3) if prag else ' '.join(intreg[cap]) if nn.endswith('.NO') else text))
            print('NO: ' + (inceput(d, 4) if prag else NOTEXT.get((d, nn)) or ('(nu se cere)' if d in PREZ else '(NO nu sta rand langa rand: e in randul .NO al capitolului)' if no == '-' else '-')))
            if not prag and not nn.endswith('.NO') and d not in PREZ:
                jur = pg[max(0, k - 2):k] + pg[k + 1:k + (6 if titlu or c[3] == 'TITLU' else 3)]
                print('VECINE: ' + ' | '.join(x[7] for x in jur if x[0] == cap and not x[1].endswith('.NO')))
            for s_ in src.get(baza, []) + sr.get(f'{d}#{ro}', []):
                print(f'DOVADA {s_[1]} {s_[2]} {s_[5]}')
            print()
    print(f'# {n} randuri asteapta verdictul altui cititor', file=sys.stderr)

def verdict(a):
    if len(a) != 3 or not re.fullmatch(r'pas\d+[a-z]?', a[1]) or not re.fullmatch(r'[a-z0-9-]+', a[2]) or a[2] in ('claude', 'masina'):
        raise F.Oprit('utilizare: randuri.py --verdict FISIER pasNNN cine   (cine: nu claude, nu masina)')
    acum = {}
    for d in documente():
        for x in pagina(d):
            acum[f'{d}#{x[1]}'] = (x[2], x[3])
    noi = []
    for c in F.tsv(a[0], 5):
        # pas276 (P52): un NU ramane scris si cand textul s-a indreptat dupa el; un DA, doar pe textul de azi
        if acum.get(c[0]) != (c[1], c[2]) and not (c[3] == 'NU' and c[0] in acum and all(re.fullmatch(r'-|[0-9a-f]{10}', x) for x in c[1:3]) and len(c[4].split()) >= 3):
            raise F.Oprit(f'{c[0]}: textul citit nu mai e cel din pagina — nimic scris')
        if c[3] not in ('DA', 'NU'):
            raise F.Oprit(f'{c[0]}: verdictul „{c[3]}” (DA sau NU) — nimic scris')
        noi.append([c[0], c[1], c[2], c[3], a[1], a[2], c[4]])
    if not noi:
        raise F.Oprit('niciun verdict citit')
    with open(os.path.join(AICI, 'verdicte.tsv'), 'a', encoding='utf-8') as h:
        h.write(''.join('\t'.join(c) + '\n' for c in noi))
    print(f'  verdicte.tsv: {len(noi)} randuri de la {a[2]}: DA {sum(c[3] == "DA" for c in noi)}, NU {sum(c[3] == "NU" for c in noi)}')

def stare(doc=None):
    rau, stari, nr = citeste()
    for (d, c), v in stari.items():
        if doc in (None, d):
            print(f'  {v:13} {d}#{c}')
    print('  ' + fraza(stari, nr)); print(f'  probleme: {len(rau)}')

def main(a):
    if a == ['--verifica']:
        verifica(); return 0
    if a == ['--scrie']:
        la_zi(); return 0
    if len(a) == 2 and a[0] == '--masina' and re.fullmatch(r'pas\d+[a-z]?', a[1]):
        masina(a[1]); return 0
    if a[:1] == ['--stare'] and len(a) < 3:
        stare(*a[1:]); return 0
    if a[:1] == ['--de-verdict'] and len(a) < 3:
        de_verdict(*a[1:]); return 0
    if a[:1] == ['--verdict']:
        verdict(a[1:]); return 0
    if a[:1] == ['--hotaraste']:
        return hotaraste(a[1:])
    print(__doc__); return 2

if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1:]))
    except (F.Oprit, OSError, UnicodeDecodeError) as x:
        print(f'randuri.py oprit: {x}', file=sys.stderr); sys.exit(2)
