#!/bin/sh
# 21-erori.sh — regula [21] a garzii norgedan: erorile gasite si corectate, pe tipuri.
# Mutata din verifica-site.sh in pas138 (pilotul „fiecare regula un script”), neschimbata.
#
# Din pas67.  scripts/erori.tsv — o eroare gasita si corectata = un rand (TAB):
#   pas  id  ancora  tip  descriere  sursa
#   tip: din scripts/limba.tsv, grupul „tip” (pas257; pana atunci lista era scrisa aici)
#   ancora: numele capitolului RO (ca in capitole-verificate.tsv, din pas128; pana atunci
#           pozitia <h2>) sau "-";  sursa: https://... sau "-"
# Nu blocheaza decat un rand stricat; altfel numara erorile pe tipuri.
# pas128: ancora trebuie sa existe in documentul randului (lista din [18], capanc); o
# pozitie numerica nu mai e primita — un capitol inserat mai sus ar muta-o in tacere.
#
# Chemare:  sh 21-erori.sh <scripts> <pregatire>
# Din pregatire citeste:  m (manifestul plat, din [1]) si capanc (ancorele, din [18]).
SCRIPT_DIR=$1; W=$2
[ -d "$SCRIPT_DIR" ] && [ -d "$W" ] || { echo "utilizare: sh $0 <scripts> <pregatire>" >&2; exit 2; }
# pas183: raportorii vin din scripts/lib.sh (o singura copie a formei citite de garda)
[ -s "$SCRIPT_DIR/lib.sh" ] || { echo "lipseste scripts/lib.sh (raportorii comuni)" >&2; exit 2; }
. "$SCRIPT_DIR/lib.sh"

ERORI="$SCRIPT_DIR/erori.tsv"
if [ ! -f "$ERORI" ]; then
  problema "lipseste scripts/erori.tsv"
else
  grep -v '^#' "$ERORI" | grep -v '^[[:space:]]*$' > "$W/r21.er"
  # pas254 (D11): o corectura stearsa trecea.  Primele 359 de randuri sunt inghetate, cu suma aici, sub
  # sigiliu; randurile noi vin dupa ele (la o resigilare, cifra si suma pot urca).
  ERORI_N=359
  ERORI_SHA=8f0f2a249f99505872af7a05713a733b573763d73cf34d13138252179e8bcfe2
  head -n "$ERORI_N" "$W/r21.er" > "$W/r21.ei"
  if command -v sha256 > /dev/null 2>&1; then a=$(sha256 -q "$W/r21.ei"); else a=$(sha256sum "$W/r21.ei" | cut -d' ' -f1); fi
  [ "$a" = "$ERORI_SHA" ] || problema "[21] istoria corecturilor s-a schimbat: primele $ERORI_N de randuri din erori.tsv nu mai sunt cele de la pas254 — o corectura nu se sterge si nu se rescrie, se adauga alta"
  # santinela: fara lista ancorelor din [18], verificarea ancorelor n-ar vedea nimic
  [ -s "$W/capanc" ] || problema "[21] lista ancorelor capitolelor (din [18]) e goala — ancorele din erori.tsv nu pot fi verificate"
  # pas257: felurile vin din limba.tsv (grupul „tip”), aceleasi la erori, la intrebari si la citiri
  grep -v '^#' "$SCRIPT_DIR/limba.tsv" 2>/dev/null | awk -F'\t' '$1 == "tip" { print $2 }' > "$W/r21.tip"
  sed -n 's/^# plasa: //p' "$ERORI" | tr ' ' '\n' > "$W/r21.pl"
  [ -s "$W/r21.pl" ] || problema "[21] lipseste randul „# plasa:” din erori.tsv — nu se poate spune cine a gasit greselile"
  [ -s "$W/r21.tip" ] || problema "[21] lipseste scripts/limba.tsv sau grupul „tip” — felurile de greseli nu pot fi verificate"
  awk -F'\t' -v MF="$W/m" -v AF="$W/capanc" -v TF="$W/r21.tip" -v PF="$W/r21.pl" '
    BEGIN { while ((getline l < TF) > 0) tip[l] = 1
            while ((getline l < PF) > 0) pl[l] = 1
            while ((getline l < MF) > 0) { split(l, x, "\t"); doc[x[1]] = 1 }
            while ((getline l < AF) > 0) { split(l, x, "\t"); anc[x[1] "\t" x[3]] = 1 } }
    # pas267 (Z7): din pas266, a saptea coloana spune ce plasa a gasit eroarea (lista: antetul lui erori.tsv, „# plasa:”)
    { nou = (substr($1, 4) + 0 >= 266) }
    NF != 6 + nou { print "erori.tsv rand " NR ": " NF " coloane, trebuie " (6 + nou) (nou ? " (ultima: gasit de)" : ""); next }
    nou && !($7 in pl) { print "erori.tsv rand " NR ": gasit de „" $7 "” — nu e in lista „# plasa:” din antet" }
    $1 !~ /^pas[0-9]+[a-z]?$/ { print "erori.tsv rand " NR ": pas \"" $1 "\"" }
    !($2 in doc) { print "erori.tsv rand " NR ": \"" $2 "\" nu e in manifest" }
    $3 ~ /^[0-9]+$/ { print "erori.tsv rand " NR ": pozitia \"" $3 "\" — din pas128 capitolul se numeste prin ancora (ca in capitole-verificate.tsv)"; next }
    $3 != "-" && ($2 in doc) && !(($2 "\t" $3) in anc) { print "erori.tsv rand " NR ": ancora \"" $3 "\" nu e un capitol RO din " $2 }
    !($4 in tip) { print "erori.tsv rand " NR ": tip \"" $4 "\"" }
    $5 ~ /^[[:space:]]*-?[[:space:]]*$/ { print "erori.tsv rand " NR ": fara descriere" }
    $6 != "-" && $6 !~ /^https:\/\// { print "erori.tsv rand " NR ": sursa \"" $6 "\" — https://... sau -" }
  ' "$W/r21.er" > "$W/r21.err" || exit 3
  if [ -s "$W/r21.err" ]; then
    while IFS= read -r l; do problema "$l"; done < "$W/r21.err"
  else
    ok "$(wc -l < "$W/r21.er" | tr -d ' ') erori gasite si corectate, pe tipuri: $(cut -f4 "$W/r21.er" | LC_ALL=C sort | uniq -c | sort -rn | awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $2, $1 }')"
    [ "$(awk -F'\t' 'NF == 7' "$W/r21.er" | wc -l)" -eq 0 ] || ok "gasite de (din pas266): $(awk -F'\t' 'NF == 7 { n[$7]++ } END { for (p in n) print n[p], p }' "$W/r21.er" | sort -rn | awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $2, $1 }')"
  fi
fi

# ── pas246 (C95): registrul incidentelor ────────────────────────────────────────────
# Orice rau raspunde la cinci intrebari (regula 7): ce, de ce a putut aparea, de ce nu l-a vazut nicio
# plasa, cat de tare e reparatia (1-4), proba.  INCHIS cere proba: un test din teste-garda.sh care
# pune greseala la loc.  Un fel care se repeta dupa ce a fost inchis cu o regula pentru om (4) nu se
# mai poate inchide tot asa.
INC="$SCRIPT_DIR/incidente.tsv"; TG="$SCRIPT_DIR/teste-garda.sh"
if [ ! -s "$INC" ] || [ ! -s "$TG" ]; then problema "[21] lipseste scripts/incidente.tsv sau scripts/teste-garda.sh — incidentele nu pot fi verificate"
else
  grep -v '^#' "$INC" | grep -v '^[[:space:]]*$' > "$W/r21.in"
  grep -E '^(t|u) +[TU][0-9]+ ' "$TG" | awk '{ print $2 }' > "$W/r21.t"
  grep -E '^(t|u) +[TU][0-9]+ ' "$TG" | awk '{ s = $0; while (match(s, /I[0-9]+/)) { print $2 "\t" substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH) } }' > "$W/r21.ti"
  # inchise inainte de regula: testele lor au fost citite atunci, dar nu le spun numele
  VECHI=" I01 I02 I03 I06 I07 I08 I09 I12 I13 I16 I17 I20 "
  awk -F'\t' -v TF="$W/r21.t" -v TI="$W/r21.ti" -v VECHI="$VECHI" '
    BEGIN { while ((getline l < TF) > 0) te[l] = 1; while ((getline l < TI) > 0) { split(l, x, "\t"); tin[x[1], x[2]] = 1 } }
    NF != 10 { print "P\tincidente.tsv, „" $1 "”: " NF " coloane, trebuie 10"; next }
    { n++; for (i = 1; i <= 10; i++) if ($i ~ /^[[:space:]]*$/) print "P\tincidente.tsv, „" $1 "”: coloana " i " goala (pune -)"
      if ($1 !~ /^I[0-9]+$/ || ($1 in are)) print "P\tincidente.tsv: id „" $1 "” (I01, o singura data)"
      are[$1] = 1
      if ($2 !~ /^20[0-9][0-9]-[01][0-9]-[0-3][0-9]$/) print "P\tincidente.tsv, „" $1 "”: data „" $2 "”"
      if ($4 !~ /^(Grav|Mediu|Usor)$/) print "P\tincidente.tsv, „" $1 "”: gravitate „" $4 "”"
      if ($10 != "DESCHIS" && $10 != "INCHIS") print "P\tincidente.tsv, „" $1 "”: stare „" $10 "” (DESCHIS sau INCHIS)"
      if ($8 !~ /^[1-4]$/ && !($8 == "-" && $10 == "DESCHIS")) print "P\tincidente.tsv, „" $1 "”: nivelul reparatiei „" $8 "” (1-4; - doar la DESCHIS)"
      if ($9 != "-") { k = split($9, x, " "); for (i = 1; i <= k; i++) if (!(x[i] in te)) print "P\tincidente.tsv, „" $1 "”: proba „" x[i] "” nu e un test din teste-garda.sh" }
      # pas267 (Z2, D9): un incident se inchide cu testul LUI: descrierea testului ii spune numele
      if ($10 == "INCHIS" && $9 != "-" && index(VECHI, " " $1 " ") == 0) { k = split($9, x, " "); al = 0
        for (i = 1; i <= k; i++) if ((x[i], $1) in tin) al = 1
        if (!al) print "P\tincidente.tsv, „" $1 "”: inchis cu un test strain — niciun test din proba nu il numeste in descrierea lui (teste-garda.sh)" }
      if ($10 == "INCHIS" && $9 == "-" && $8 != 4) print "P\tincidente.tsv, „" $1 "”: INCHIS fara proba — greseala se pune la loc si trebuie prinsa"
      if ($10 == "INCHIS" && $8 == 4 && fel[$3]) print "P\tincidente.tsv, „" $1 "”: felul „" $3 "” s-a repetat — o regula pentru om nu mai ajunge"
      fel[$3]++
      if ($10 == "DESCHIS") { d++; if ($4 == "Grav") gr++; lst = lst " " $1 } else c++ }
    END { if (!n) print "P\tincidente.tsv nu are niciun rand"
          printf "S\t%d incidente: %d inchise cu proba, %d deschise (Grav %d):%s\n", n, c, d, gr, lst }' "$W/r21.in" > "$W/r21.io" || exit 3
  grep '^P	' "$W/r21.io" | cut -f2- > "$W/r21.ip"
  if [ -s "$W/r21.ip" ]; then while IFS= read -r l; do problema "$l"; done < "$W/r21.ip"
  else ok "$(grep '^S	' "$W/r21.io" | cut -f2-)"; fi
fi

# ── pas267 (Z2): registrele raului doar cresc ───────────────────────────────────────
# Auditul din 28 dec. 2026: o corectura stearsa (D11), un incident Grav sters (N06) si ratarile cititorilor
# scrise „gasit” (N04) treceau.  Doua plase:  1. inceputul fiecarui registru e inghetat, cu suma aici, sub
# sigiliu (la o resigilare, cifra si suma pot urca);  2. randurile de dupa el se compara cu ultimul commit
# si cu ce e publicat (origin/main).  La un incident se pot schimba doar nivelul, proba si starea.
# Limita: in CI si dupa push, a doua plasa n-are cu ce compara; atunci ramane prima, si aplica.sh, inainte.
INC_N=20; INC_SHA=e441ddea546440ef31aaee979ac774b90eb386fbc878beb6888c64a9d045e3de
CIT_N=234; CIT_SHA=b8c9a6cc4f4204cdfd7c09d80dd31141493ec7db61e1d3316fa33dc09fb556d1
r21_sha() { if command -v sha256 > /dev/null 2>&1; then sha256 -q "$1"; else sha256sum "$1" | cut -d' ' -f1; fi; }
r21_rand() { grep -v '^#' | grep -v '^[[:space:]]*$' | if [ "$1" = incidente ]; then cut -f1-6; else cat; fi; }
r21_rand incidente < "$INC" | head -n "$INC_N" > "$W/r21.z"
[ "$(r21_sha "$W/r21.z")" = "$INC_SHA" ] || problema "[21] istoria incidentelor s-a schimbat: primele $INC_N din incidente.tsv nu mai sunt cele de la pas267 — un incident se inchide cu proba, nu se sterge si nu se rescrie"
r21_rand citiri < "$SCRIPT_DIR/citiri.tsv" | head -n "$CIT_N" > "$W/r21.z"
[ "$(r21_sha "$W/r21.z")" = "$CIT_SHA" ] || problema "[21] scorul cititorilor s-a schimbat: primele $CIT_N randuri din citiri.tsv nu mai sunt cele de la pas267 — o ratare ramane scrisa"
for z in erori incidente citiri verdicte; do
  if [ ! -f "$SCRIPT_DIR/$z.tsv" ]; then problema "lipseste scripts/$z.tsv"; continue; fi
  r21_rand "$z" < "$SCRIPT_DIR/$z.tsv" > "$W/r21.acum"
  for b in HEAD origin/main; do
    git -C "$SCRIPT_DIR/.." show "$b:scripts/$z.tsv" 2>/dev/null | r21_rand "$z" > "$W/r21.baza"
    [ -s "$W/r21.baza" ] || continue
    awk 'NR == FNR { are[$0]++; next } are[$0]-- <= 0' "$W/r21.acum" "$W/r21.baza"
  done | sort -u > "$W/r21.lipsa"
  while IFS= read -r l; do problema "$z.tsv: un rand din registru a fost sters sau schimbat (registrele raului doar cresc): „$(printf '%s' "$l" | tr '\t' '|' | cut -c1-150)”"; done < "$W/r21.lipsa"
done
git -C "$SCRIPT_DIR/.." rev-parse -q --verify HEAD > /dev/null 2>&1 && ok "erori, incidente, citiri, verdicte: niciun rand sters sau schimbat fata de ultimul commit si de ce e publicat" || atentie "[21] fara istoria git, registrele raului se verifica doar prin inceputul lor inghetat"

# ── pas257 (regulile 6 si 8): cititul, masurat — intrebarile si scorul cititorilor ─────
if python3 -I -B "$SCRIPT_DIR/citire.py" --verifica > "$W/r21.c" 2> "$W/r21.ce" && [ -s "$W/r21.c" ]; then cat "$W/r21.c"
else problema "[21] cititul nu s-a putut verifica: $(tail -n 1 "$W/r21.ce")"; fi
exit 0
