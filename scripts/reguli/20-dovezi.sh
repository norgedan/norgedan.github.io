#!/bin/sh
# 20-dovezi.sh — regula [20] a garzii norgedan: dovezile afirmatiilor (surse.tsv).
# Mutata din verifica-site.sh in pas143 („fiecare regula un script”), cu logica neschimbata.
#
# Din pas67.  „verificat” in afirmatii.tsv e o declaratie.  Aici sta dovada:
#   scripts/surse.tsv — un rand = o sursa citita pentru o afirmatie (TAB):
#     id  nivel  url  accesat  cine  citat
#   nivel   P = primara (institutia care masoara, documentul oficial, studiul original)
#           S = secundara serioasa (agentie, presa de referinta)
#           T = tertiara (blog, agregator, enciclopedie) — nu ajunge niciodata singura
#   accesat AAAA-LL-ZZ — ziua in care sursa a fost citita
#   cine    cine a citit sursa: „claude” sau numele omului (litere mici).  Limita
#           spusa deschis: o afirmatie citita doar de Claude n-a vazut ochi
#           independenti; raportul le numara separat.
#   citat   textul exact din sursa, intre « », sau "-".  Exact = copiat din pagina,
#           nu din rezumatul unui instrument: altfel "-".
# Regula: FAPT verificat = cel putin o sursa P, sau doua S din domenii diferite.
#         ESTIMARE verificata = cel putin o sursa P sau S.  INTERPRETARE si CREDINTA:
#         sursele sunt binevenite, nu obligatorii.
#   scripts/surse-datorie.txt — afirmatiile mai vechi decat registrul de surse (pas67),
#   inca fara dovezi; lista doar scade.  O afirmatie noua, fara surse, blocheaza.
#
# pas245 (C96, „Dovedit, nu declarat”): cifra din text, confruntata cu citatul.  Pe 20 dec. 2026, o
# cifra falsa pusa intentionat (651 in loc de 156 de morti la Minab), re-inghetata cu procedura
# legala, trecea cu „totul in regula”: garda compara textul cu amprenta lui, nu cu sursa.  Acum:
#   - fiecare cifra dintr-un marcaj verificat (RO si NO) trebuie sa fie intr-un citat al afirmatiei;
#   - daca nu e, sta in scripts/datorii.tsv (fel „cifra”): datorie veche sau explicata, cu motiv;
#     altfel PROBLEMA.  Datoria veche are un plafon scris AICI (MAX_CIFRE), sub sigiliul lui Bogdan:
#     nu creste adaugand randuri; cand scade, plafonul se coboara;
#   - B26: registrele evenimentelor sunt bune (eveniment.sh), iar cifrele unui efect (efecte.tsv)
#     sunt in afirmatia lui (afirmatii.tsv).
# Limite, spuse: anii nu se confrunta; o cifra scrisa in cuvinte in textul nostru nu e vazuta; doua
# cifre ale aceleiasi afirmatii schimbate intre ele trec, daca amandoua sunt in citate; un citat
# copiat gresit nu se vede aici, ci la --surse.
#
# Chemare:  sh 20-dovezi.sh <scripts> <pregatire>
# Din pregatire citeste:  af (afirmatiile), amptxt (textul marcajelor), amandoua din [13].  Scrie:  r20.sr (randurile din
# surse.tsv fara comentarii), r20.*.
SCRIPT_DIR=$1; W=$2
[ -d "$SCRIPT_DIR" ] && [ -d "$W" ] || { echo "utilizare: sh $0 <scripts> <pregatire>" >&2; exit 2; }
# pas183: raportorii vin din scripts/lib.sh (o singura copie a formei citite de garda)
[ -s "$SCRIPT_DIR/lib.sh" ] || { echo "lipseste scripts/lib.sh (raportorii comuni)" >&2; exit 2; }
. "$SCRIPT_DIR/lib.sh"
[ -s "$SCRIPT_DIR/lib.awk" ] || { echo "lipseste sau e goala biblioteca scripts/lib.awk" >&2; exit 3; }
LIB_AWK=$(cat "$SCRIPT_DIR/lib.awk")
# santinela: fara afirmatiile din [13], nicio sursa n-ar avea de cine sa se lege
[ -s "$W/af" ] || problema "[20] lista afirmatiilor (din [13]) e goala — dovezile nu pot fi judecate"

SURSE="$SCRIPT_DIR/surse.tsv"; SDAT="$SCRIPT_DIR/surse-datorie.txt"
if [ ! -f "$SURSE" ] || [ ! -f "$SDAT" ]; then
  problema "lipseste scripts/surse.tsv sau scripts/surse-datorie.txt"
else
  grep -v '^#' "$SURSE" | grep -v '^[[:space:]]*$' > "$W/r20.sr"
  grep -v '^#' "$SDAT" | grep -v '^[[:space:]]*$' | LC_ALL=C sort -u > "$W/r20.sd"
  AZI=$(date +%Y-%m-%d)
  awk -F'\t' -v AF="$W/af" -v SD="$W/r20.sd" -v AZI="$AZI" "$LIB_AWK"'
    BEGIN { while ((getline l < AF) > 0) { split(l, x, "\t"); et[x[1]] = x[2]; st[x[1]] = x[3] }
            while ((getline l < SD) > 0) dat[l] = 1 }
    NF != 6 { print "surse.tsv rand " NR ": " NF " coloane, trebuie 6"; next }
    { for (i = 1; i <= 6; i++) if ($i ~ /^[[:space:]]*$/) { print "surse.tsv rand " NR ": coloana " i " goala (se scrie -)"; next } }
    !($1 in et) { print "surse.tsv: \"" $1 "\" nu e in afirmatii.tsv"; next }
    $2 !~ /^[PST]$/ { print "surse.tsv " $1 ": nivel \"" $2 "\" — P, S sau T" }
    $3 !~ /^https:\/\/[^ ]+\.[^ ]+/ { print "surse.tsv " $1 ": adresa \"" $3 "\" — trebuie https://..." }
    !dataok($4) { print "surse.tsv " $1 ": accesat \"" $4 "\" — trebuie o data reala AAAA-LL-ZZ" }
    $4 > AZI { print "surse.tsv " $1 ": accesat " $4 " e in viitor" }
    $5 !~ /^[a-z][a-z-]*$/ { print "surse.tsv " $1 ": cine \"" $5 "\" — un nume, litere mici" }
    $6 != "-" && ($6 !~ /^«.*»$/ || split($6, w, " ") < 4) { print "surse.tsv " $1 ": citat — intre « », minim 4 cuvinte, sau -" }
    { n[$1]++; if ($2 == "P") p[$1]++; if ($2 == "S" && !((($1) SUBSEP dom($3)) in sd)) { sd[$1, dom($3)] = 1; s[$1]++ }
      if ($5 == "claude") cl[$1] = 1; else om[$1] = 1; if ($6 != "-") ct[$1] = 1 }
    END {
      for (i in et) {
        if (st[i] != "verificat") continue
        nevoie = (et[i] == "FAPT") ? "F" : (et[i] == "ESTIMARE") ? "E" : ""
        if (nevoie == "") continue
        ok = (nevoie == "F") ? (p[i] > 0 || s[i] >= 2) : (p[i] > 0 || s[i] > 0)
        if (i in dat) { if (ok) print "DATORIE-STINSA\t" i; continue }
        if (!(i in n)) print "afirmatia \"" i "\" (" et[i] ") nu are nicio sursa in surse.tsv si nu e in surse-datorie.txt"
        else if (!ok) print "afirmatia \"" i "\" (" et[i] "): dovezi insuficiente — " (nevoie == "F" ? "un FAPT cere o sursa P sau doua S din domenii diferite" : "o ESTIMARE cere o sursa P sau S")
      }
      for (i in dat) if (!(i in et)) print "surse-datorie.txt: \"" i "\" nu mai e in afirmatii.tsv — scoate-l"
      for (i in n) { N++; if (i in om) O++; else C++; if (!(i in ct)) X++ }
      printf "STAT\t%d\t%d\t%d\t%d\n", N, C, O, X
    }' "$W/r20.sr" > "$W/r20.err" || exit 3
  grep -v '^STAT	' "$W/r20.err" | grep -v '^DATORIE-STINSA	' > "$W/r20.p"
  if [ -s "$W/r20.p" ]; then
    while IFS= read -r l; do problema "$l"; done < "$W/r20.p"
  else
    set -- $(grep '^STAT	' "$W/r20.err" | cut -f2- | tr '\t' ' ')
    ok "$1 afirmatii cu dovezi in surse.tsv, toate cu sursa suficienta; citite doar de Claude: $2, si de un om: $3; fara citat exact: $4"
  fi
  grep '^DATORIE-STINSA	' "$W/r20.err" | cut -f2 | while IFS= read -r i; do atentie "surse-datorie.txt: \"$i\" are acum dovezi suficiente — scoate-l din datorie"; done
  nd=$(wc -l < "$W/r20.sd" | tr -d ' ')
  [ "$nd" -gt 0 ] && atentie "$nd afirmatii verificate inainte de pas67, inca fara dovezi in surse.tsv (datoria; scade, nu creste)"
fi

# ── pas245: cifra din text, in citatul sursei ───────────────────────────────────────
MAX_CIFRE=174
DATORII="$SCRIPT_DIR/datorii.tsv"; CIFRE_AWK="$SCRIPT_DIR/cifre.awk"
if [ ! -s "$DATORII" ] || [ ! -s "$CIFRE_AWK" ]; then problema "[20] lipseste scripts/datorii.tsv sau scripts/cifre.awk — cifrele nu pot fi confruntate cu citatele"
elif [ ! -s "$W/amptxt" ] || [ ! -s "$W/r20.sr" ]; then problema "[20] textul marcajelor (din [13]) sau surse.tsv e gol — cifrele nu pot fi confruntate cu citatele"
else
  grep -v '^#' "$DATORII" | grep -v '^[[:space:]]*$' > "$W/r20.dt"
  cat > "$W/r20.c.awk" <<'AWK'
BEGIN {
  while ((getline l < AF) > 0) { split(l, x, "\t"); st[x[1]] = x[3]; et[x[1]] = x[2] }
  while ((getline l < SR) > 0) { split(l, x, "\t"); if (x[6] == "-") continue
    cifre_citat(x[6], Q); for (q in Q) { are[x[1], q] = 1; delete Q[q] } }
  while ((getline l < DT) > 0) { r++; n = split(l, x, "\t")
    if (n != 5) { print "P\tdatorii.tsv, randul „" x[1] " " x[2] "”: " n " coloane, trebuie 5"; continue }
    if (x[1] !~ /^(cifra|scurt|termen)$/) print "P\tdatorii.tsv: fel „" x[1] "” (cifra, scurt sau termen)"
    if (x[4] != "veche" && x[4] != "explicata") print "P\tdatorii.tsv, „" x[2] " " x[3] "”: stare „" x[4] "” (veche sau explicata)"
    if (x[4] == "explicata" && split(x[5], y, " ") < 3) print "P\tdatorii.tsv, „" x[2] " " x[3] "”: explicata fara motiv (minim 3 cuvinte)"
    if (x[1] != "cifra") continue
    if ((x[2], x[3]) in dat) print "P\tdatorii.tsv: „" x[2] " " x[3] "” de doua ori"
    dat[x[2], x[3]] = x[4]; ord[++d] = x[2] SUBSEP x[3] }
}
st[$1] != "verificat" || et[$1] == "CREDINTA" { next }
{ cifre($3, A)
  for (a in A) { k = $1 SUBSEP a; if (k in vaz) continue; vaz[k] = 1; N++
    if (k in are) { G++; continue }
    if (k in dat) { if (dat[k] == "veche") V++; else X++; continue }
    print "P\tcifra " a " din „" $1 "” (" $2 ") nu e in niciun citat din surse.tsv — citeste sursa: ori textul e gresit, ori lipseste citatul care o spune" } }
END {
  if (N == 0) print "P\t[20] nicio cifra citita din marcaje — confruntarea cu citatele n-a verificat nimic"
  for (i = 1; i <= d; i++) { k = ord[i]; split(k, y, SUBSEP)
    if (!(k in vaz)) print "A\tdatorii.tsv: cifra " y[2] " nu mai e in „" y[1] "” — scoate randul"
    else if (k in are) print "A\tdatorii.tsv: cifra " y[2] " din „" y[1] "” e acum intr-un citat — scoate randul" }
  if (V > MAX) print "P\tdatoria cifrelor fara citat a crescut: " V ", plafonul e " MAX " (MAX_CIFRE, in 20-dovezi.sh) — o cifra noua vine cu citatul ei"
  printf "S\t%d\t%d\t%d\t%d\t%d\n", N, G, V, X, MAX
}
AWK
  LC_ALL=C awk -F'\t' -v AF="$W/af" -v SR="$W/r20.sr" -v DT="$W/r20.dt" -v MAX="$MAX_CIFRE" -f "$CIFRE_AWK" -f "$W/r20.c.awk" "$W/amptxt" > "$W/r20.cf" || exit 3
  grep '^P	' "$W/r20.cf" | cut -f2- | LC_ALL=C sort > "$W/r20.cp"
  while IFS= read -r l; do problema "$l"; done < "$W/r20.cp"
  na=$(grep -c '^A	' "$W/r20.cf")
  [ "$na" -gt 0 ] && { atentie "$na randuri din datorii.tsv nu mai sunt datorii:"; grep '^A	' "$W/r20.cf" | cut -f2- | LC_ALL=C sort | sed 's/^/             /'; }
  set -- $(grep '^S	' "$W/r20.cf" | cut -f2-)
  [ -s "$W/r20.cp" ] || ok "$1 cifre din afirmatiile verificate: $2 gasite in citatul sursei, $4 explicate"
  [ "${3:-0}" -gt 0 ] && atentie "$3 cifre vechi fara citat care sa le spuna (datoria, plafon $5; scade, nu creste): datorii.tsv"
fi

# ── pas245 (B26): evenimentele si efectele lor ──────────────────────────────────────
if [ ! -s "$SCRIPT_DIR/efecte.tsv" ] || [ ! -s "$CIFRE_AWK" ]; then problema "[20] lipseste scripts/efecte.tsv sau scripts/cifre.awk — efectele nu pot fi verificate"
elif ! sh "$SCRIPT_DIR/eveniment.sh" > "$W/r20.evo" 2>&1; then
  if grep -q '^PROBLEMA ' "$W/r20.evo"; then grep '^PROBLEMA ' "$W/r20.evo" | sed 's/^PROBLEMA //' > "$W/r20.ev"; while IFS= read -r l; do problema "$l"; done < "$W/r20.ev"
  else problema "[20] eveniment.sh s-a oprit: $(head -n 1 "$W/r20.evo")"; fi
else
  cat > "$W/r20.e.awk" <<'AWK'
BEGIN { while ((getline l < AF) > 0) { split(l, x, "\t"); tx[x[1]] = x[4] } }
/^#/ || NF != 7 { next }
{ n++; cifre($7, A); cifre(tx[$3], B)
  for (a in A) { c++; if (!(a in B)) print "P\tefecte.tsv, randul " FNR " (" $1 "): cifra " a " nu e in afirmatia „" $3 "” din afirmatii.tsv — registrul a ramas in urma sau spune mai mult decat afirmatia" } }
END { if (n == 0 || c == 0) print "P\t[20] niciun efect sau nicio cifra citita din efecte.tsv — nu s-a verificat nimic"; printf "S\t%d\t%d\n", n, c }
AWK
  LC_ALL=C awk -F'\t' -v AF="$W/af" -f "$CIFRE_AWK" -f "$W/r20.e.awk" "$SCRIPT_DIR/efecte.tsv" > "$W/r20.ef" || exit 3
  if grep -q '^P	' "$W/r20.ef"; then grep '^P	' "$W/r20.ef" | cut -f2- | LC_ALL=C sort > "$W/r20.ev"; while IFS= read -r l; do problema "$l"; done < "$W/r20.ev"
  else set -- $(grep '^S	' "$W/r20.ef" | cut -f2-); ok "$1 efecte ale evenimentelor, registrele bune, toate cele $2 cifre ale lor sunt in afirmatiile din care vin"; fi
fi

# ── pas246 (C95): cele trei stari ───────────────────────────────────────────────────
# „verificat” din afirmatii.tsv e o declaratie.  Starea o socoteste masina, nu o scrie nimeni:
#   DOVEDIT    citatele gasite de masina pe pagina (citate.tsv) ajung singure pentru regula
#              surselor, iar fiecare cifra din text e intr-unul din ele (sau explicata)
#   CITIT      are citat, dar masina nu l-a putut gasi, sau o cifra nu e in el: ramane cuvantul cititorului
#   DECLARAT   niciun citat
# Un citat NEGASIT pe pagina lui e spus pe nume: pagina s-a schimbat sau citatul nu e exact.
CIT="$SCRIPT_DIR/citate.tsv"
if [ ! -s "$CIT" ] || [ ! -s "$W/amptxt" ]; then problema "[20] lipseste scripts/citate.tsv (sau textul marcajelor) — starile DOVEDIT, CITIT, DECLARAT nu se pot socoti"
else
  cat > "$W/r20.s.awk" <<'AWK'
BEGIN {
  while ((getline l < AF) > 0) { split(l, x, "\t"); st[x[1]] = x[3]; et[x[1]] = x[2] }
  while ((getline l < CT) > 0) { if (l ~ /^#/) continue
    if (split(l, x, "\t") != 5 || x[3] !~ /^(GASIT|NEGASIT|NECITIT)$/) { print "P\tcitate.tsv: rand stricat (5 coloane; GASIT, NEGASIT sau NECITIT) — se scrie doar cu citeste-sursa.py --confrunta"; continue }
    g[x[1], x[2]] = x[3]; nc++ }
  if (!nc) print "P\tcitate.tsv nu are niciun rand"
  while ((getline l < SR) > 0) { split(l, x, "\t"); if (x[6] == "-") continue
    arecit[x[1]] = 1; v = g[x[3], x[6]]
    if (v == "NEGASIT") { print "N\t" x[1] " — " x[3]; continue }
    if (v == "") { nou++; continue }
    if (v != "GASIT") continue
    if (x[2] == "P") p[x[1]]++
    else if (x[2] == "S" && !((x[1], dom(x[3])) in sd)) { sd[x[1], dom(x[3])] = 1; s[x[1]]++ }
    cifre_citat(x[6], Q); for (q in Q) { are[x[1], q] = 1; delete Q[q] } }
  while ((getline l < DT) > 0) { split(l, x, "\t"); if (x[1] == "cifra" && x[4] == "explicata") are[x[2], x[3]] = 1 }
}
{ cifre($3, A); for (a in A) if (!(($1, a) in are)) lipsa[$1] = 1 }
END {
  for (i in et) { if (st[i] != "verificat" || (et[i] != "FAPT" && et[i] != "ESTIMARE")) continue
    n++; ok = (et[i] == "FAPT") ? (p[i] > 0 || s[i] >= 2) : (p[i] > 0 || s[i] > 0)
    if (!(i in arecit)) d++; else if (ok && !(i in lipsa)) dov++; else c++ }
  printf "S\t%d\t%d\t%d\t%d\t%d\n", n, dov, c, d, nou }
AWK
  LC_ALL=C awk -F'\t' -v AF="$W/af" -v CT="$CIT" -v SR="$W/r20.sr" -v DT="$W/r20.dt" -f "$SCRIPT_DIR/lib.awk" -f "$CIFRE_AWK" -f "$W/r20.s.awk" "$W/amptxt" > "$W/r20.st" || exit 3
  grep '^P	' "$W/r20.st" | cut -f2- | LC_ALL=C sort -u > "$W/r20.sp"
  while IFS= read -r l; do problema "$l"; done < "$W/r20.sp"
  set -- $(grep '^S	' "$W/r20.st" | cut -f2-)
  [ "${1:-0}" -gt 0 ] || problema "[20] nicio afirmatie socotita — starile nu spun nimic"
  ok "din $1 fapte si estimari: DOVEDIT $2, CITIT $3, DECLARAT $4"
  [ "${5:-0}" -gt 0 ] && atentie "$5 citate inca neconfruntate de masina cu pagina lor (citeste-sursa.py --lot, apoi --confrunta)"
  nn=$(grep -c '^N	' "$W/r20.st")
  [ "$nn" -gt 0 ] && { atentie "$nn citate nu mai sunt pe pagina lor (pagina schimbata sau citat inexact):"; grep '^N	' "$W/r20.st" | cut -f2- | LC_ALL=C sort | sed 's/^/             /'; }
fi
# ── pas254 (C100): sursa, pagina pastrata, timpul ───────────────────────────────────
# Auditul din 24 dec. 2026: o sursa S rebotezata P (D7), un NEGASIT rescris GASIT (D5) si un termen
# depasit (D12) treceau.  Listele de pornire sunt inghetate, cu suma aici, sub sigiliu.
CITATE_SHA=7798acbf9946aefa6b9548fda6510c919d7941d63a3b407c4423e71e094b754d
MAX_TERMEN=46
DP="$SCRIPT_DIR/domenii-primare.tsv"; CP="$SCRIPT_DIR/citate-pornire.txt"; SRR="$SCRIPT_DIR/surse-randuri.tsv"
if [ ! -s "$DP" ] || [ ! -s "$SRR" ]; then problema "[20] lipseste scripts/domenii-primare.tsv sau scripts/surse-randuri.tsv — sursele primare nu pot fi verificate"
else
  grep -v '^#' "$SRR" | grep -v '^[[:space:]]*$' | cat "$W/r20.sr" - | awk -F'\t' -v DP="$DP" '
    BEGIN { while ((getline l < DP) > 0) { if (l ~ /^#/ || l ~ /^[ \t]*$/) continue
              n = split(l, x, "\t"); if (n != 2 || split(x[2], w, " ") < 3) print "P\tdomenii-primare.tsv, „" x[1] "”: domeniu si motiv (minim 3 cuvinte)"; d[x[1]] = 1; nd++ }
            if (!nd) print "P\tdomenii-primare.tsv nu are niciun domeniu" }
    $2 == "P" { u = $3; sub(/^https:\/\/(www\.)?/, "", u); w0 = u; sub(/\/.*/, "", u); np++
      if (!(u in d) && !(w0 in d)) print "P\tsursa „" $1 "” e trecuta P, dar " u " nu e in domenii-primare.tsv — e institutia, documentul sau studiul insusi? atunci domeniul intra acolo, cu motiv; altfel S" }
    END { if (!np) print "P\t[20] nicio sursa primara citita"; printf "S\t%d\t%d\n", np, nd }' > "$W/r20.dp" || exit 3
  if grep -q '^P	' "$W/r20.dp"; then grep '^P	' "$W/r20.dp" | cut -f2- | LC_ALL=C sort -u > "$W/r20.dq"; while IFS= read -r l; do problema "$l"; done < "$W/r20.dq"
  else set -- $(grep '^S	' "$W/r20.dp" | cut -f2-); ok "$1 surse primare, toate de la cele $2 domenii sau pagini declarate"; fi
fi
if [ ! -s "$CP" ]; then problema "[20] lipseste scripts/citate-pornire.txt — citatele noi nu se pot deosebi de cele vechi"
else
  if command -v sha256 > /dev/null 2>&1; then a=$(sha256 -q "$CP"); else a=$(sha256sum "$CP" | cut -d' ' -f1); fi
  [ "$a" = "$CITATE_SHA" ] || problema "scripts/citate-pornire.txt s-a schimbat — lista de pornire e inghetata"
  J="$SCRIPT_DIR/../../norgedan-jurnal"; if [ -d "$J" ]; then J="$J/citiri"; else J=-; fi
  python3 -I -B "$SCRIPT_DIR/citeste-sursa.py" --arhive "$J" "$CIT" "$CP" > "$W/r20.ar" 2> "$W/r20.ae"
  if [ ! -s "$W/r20.ar" ]; then problema "[20] citatele noi nu s-au putut confrunta cu arhivele: $(tail -n 1 "$W/r20.ae")"
  else while IFS= read -r l; do case $l in "PROBLEMA "*) problema "${l#PROBLEMA }" ;; "OK "*) ok "${l#OK       }" ;; esac; done < "$W/r20.ar"; fi
fi
# termenele: ATENTIE la depasire ([13]); aici, dupa 14 zile, opreste — si evenimentele sunt pazite
EVT="$SCRIPT_DIR/evenimente.tsv"
if [ ! -s "$EVT" ]; then problema "[20] lipseste scripts/evenimente.tsv — termenele evenimentelor nu pot fi verificate"
else
  { awk -F'\t' '{ print "afirmatia\t" $1 "\t" $8 "\t" $2 "\t" $6 }' "$W/af"
    grep -v '^#' "$EVT" | grep -v '^[[:space:]]*$' | awk -F'\t' '{ print "evenimentul\t" $1 "\t" $6 "\t-\t-" }'; } | awk -F'\t' -v AZI="$AZI" -v DT="$W/r20.dt" -v MAX="$MAX_TERMEN" '
    function zi(s,   a, y, m) { split(s, a, "-"); y = a[1] + 0; m = a[2] + 0; if (m < 3) { y--; m += 12 }
      return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + a[3] }
    BEGIN { while ((getline l < DT) > 0) { split(l, x, "\t"); if (x[1] == "termen") { dt[x[2]] = x[4]; o[++k] = x[2] } } }
    { n[$1]++; if ($1 == "afirmatia") af[$2] = 1 }
    $3 != "-" { if ($3 !~ /^20[0-9][0-9]-[01][0-9]-[0-3][0-9]$/) next
      t = zi(AZI) - zi($3)
      if (t > 14) print "P\t" $1 " „" $2 "”: termenul " $3 " e depasit de " t " zile (cel mult 14) — se confrunta din nou cu sursa"
      else if (t >= 0 && $1 == "evenimentul") print "A\tevenimentul „" $2 "”: termenul " $3 " a trecut — dupa 14 zile opreste push-ul"
      if ($2 in dt) print "A\tdatorii.tsv: „" $2 "” are acum termen — scoate randul"; next }
    $1 == "afirmatia" && ($4 == "FAPT" || $4 == "ESTIMARE") && $5 ~ /20(2[6-9]|[3-9][0-9])/ {
      if (!($2 in dt)) print "P\tafirmatia „" $2 "” e despre " $5 " si nu are termen de reverificare — un termen, sau „termen” in datorii.tsv, explicata"
      else if (dt[$2] == "veche") V++; else X++ }
    END { for (i = 1; i <= k; i++) if (!(o[i] in af)) print "P\tdatorii.tsv: „" o[i] "” (termen) nu e in afirmatii.tsv"
      if (!n["afirmatia"] || !n["evenimentul"]) print "P\t[20] niciun termen citit"
      if (V > MAX) print "P\tdatoria termenelor a crescut: " V ", plafonul e " MAX " (MAX_TERMEN)"
      printf "S\t%d\t%d\t%d\t%d\n", n["afirmatia"], n["evenimentul"], V, X }' > "$W/r20.te" || exit 3
  grep '^P	' "$W/r20.te" | cut -f2- > "$W/r20.tp"; while IFS= read -r l; do problema "$l"; done < "$W/r20.tp"
  grep '^A	' "$W/r20.te" | cut -f2- > "$W/r20.ta"; while IFS= read -r l; do atentie "$l"; done < "$W/r20.ta"
  set -- $(grep '^S	' "$W/r20.te" | cut -f2-)
  [ -s "$W/r20.tp" ] || ok "termenele a $1 afirmatii si $2 evenimente: niciunul depasit de peste 14 zile"
  [ "${3:-0}" -gt 0 ] && atentie "$3 afirmatii vechi despre 2026 fara termen de reverificare (datoria, plafon $MAX_TERMEN): datorii.tsv"
fi
# ── pas267 (Z3): ziua cautarii ──────────────────────────────────────────────────────
# O cifra ramasa in urma trecea cat timp termenul ei era in viitor (N11, cazul CSIS).  Termenul spune cand
# TREBUIE cautat; cautari.tsv spune cand S-A cautat si ce s-a gasit.  O afirmatie vie (cu termen) e „la zi”
# doar daca a fost cautata in ultimele 90 de zile.  Cele de dinainte de pas267, necautate: datoria, cu plafon.
# Un termen nu se muta mai incolo fara o cautare din ultimele 30 de zile.
# Limita: ca omul care a cautat a cautat bine, masina nu poate sti; de aceea se scrie si unde.
MAX_NECAUTATE=108
CAU="$SCRIPT_DIR/cautari.tsv"
if [ ! -s "$CAU" ]; then problema "[20] lipseste scripts/cautari.tsv — nu se stie cand a fost cautata ultima data o afirmatie vie"
else
  : > "$W/r20.t0"
  for b in HEAD origin/main; do git -C "$SCRIPT_DIR/.." show "$b:scripts/afirmatii.tsv" 2>/dev/null | grep -v '^#' | awk -F'\t' 'NF == 8 { print $1 "\t" $8 }' >> "$W/r20.t0"; done
  awk -F'\t' -v CAU="$CAU" -v T0="$W/r20.t0" -v AZI="$AZI" -v MAX="$MAX_NECAUTATE" '
    function zi(s,   a, y, m) { split(s, a, "-"); y = a[1] + 0; m = a[2] + 0; if (m < 3) { y--; m += 12 }
      return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + a[3] }
    BEGIN { while ((getline l < CAU) > 0) { if (l ~ /^#/ || l ~ /^[ \t]*$/) continue
              n = split(l, x, "\t")
              if (n != 5 || x[2] !~ /^20[0-9][0-9]-[01][0-9]-[0-3][0-9]$/ || x[3] !~ /^(NESCHIMBAT|SCHIMBAT)$/ || x[4] !~ /^[a-z0-9-]+$/ || split(x[5], w, " ") < 3) { print "P\tcautari.tsv, „" x[1] "”: rand stricat (id, data, NESCHIMBAT sau SCHIMBAT, cine, unde a cautat: minim 3 cuvinte)"; continue }
              if (zi(x[2]) > zi(AZI)) print "P\tcautari.tsv, „" x[1] "”: cautata in viitor (" x[2] ")"
              c[x[1]] = 1; if (zi(x[2]) > d[x[1]]) d[x[1]] = zi(x[2]) }
            while ((getline l < T0) > 0) { split(l, x, "\t"); if (x[2] != "-" && (!(x[1] in t0) || x[2] < t0[x[1]])) t0[x[1]] = x[2] } }
    { af[$1] = 1 }
    $8 != "-" { viu++
      if (($1 in t0) && $8 > t0[$1] && !(($1 in d) && zi(AZI) - d[$1] <= 30)) print "P\tafirmatia „" $1 "”: termenul a fost mutat de la " t0[$1] " la " $8 ", fara o cautare noua in cautari.tsv — intai se cauta, apoi se muta termenul"
      if (!($1 in d)) lips++; else if (zi(AZI) - d[$1] <= 90) bun++; else { vechi++; print "A\t„" $1 "”: cautata ultima data acum " zi(AZI) - d[$1] " zile — nu mai e „la zi”" } }
    END { for (i in c) if (!(i in af)) print "P\tcautari.tsv: „" i "” nu e in afirmatii.tsv"
      if (!viu) print "P\t[20] nicio afirmatie vie citita"
      if (lips > MAX) print "P\tafirmatiile vii fara nicio cautare scrisa au crescut: " lips ", plafonul e " MAX " (MAX_NECAUTATE) — una noua vine cu randul ei in cautari.tsv"
      printf "S\t%d\t%d\t%d\t%d\n", viu, bun, vechi, lips }' "$W/af" > "$W/r20.ca" || exit 3
  grep '^P	' "$W/r20.ca" | cut -f2- | LC_ALL=C sort > "$W/r20.cb"; while IFS= read -r l; do problema "$l"; done < "$W/r20.cb"
  grep '^A	' "$W/r20.ca" | cut -f2- | LC_ALL=C sort > "$W/r20.cc"; while IFS= read -r l; do atentie "$l"; done < "$W/r20.cc"
  set -- $(grep '^S	' "$W/r20.ca" | cut -f2-)
  [ -s "$W/r20.cb" ] || ok "din $1 afirmatii vii, $2 sunt „la zi”: cautate in ultimele 90 de zile"
  [ "${4:-0}" -gt 0 ] && atentie "$4 afirmatii vii fara nicio cautare scrisa (datoria, plafon $MAX_NECAUTATE; scade, nu creste): cautari.tsv"
fi
exit 0
