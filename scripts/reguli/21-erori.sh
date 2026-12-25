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
  [ -s "$W/r21.tip" ] || problema "[21] lipseste scripts/limba.tsv sau grupul „tip” — felurile de greseli nu pot fi verificate"
  awk -F'\t' -v MF="$W/m" -v AF="$W/capanc" -v TF="$W/r21.tip" '
    BEGIN { while ((getline l < TF) > 0) tip[l] = 1
            while ((getline l < MF) > 0) { split(l, x, "\t"); doc[x[1]] = 1 }
            while ((getline l < AF) > 0) { split(l, x, "\t"); anc[x[1] "\t" x[3]] = 1 } }
    NF != 6 { print "erori.tsv rand " NR ": " NF " coloane, trebuie 6"; next }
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
  awk -F'\t' -v TF="$W/r21.t" '
    BEGIN { while ((getline l < TF) > 0) te[l] = 1 }
    NF != 10 { print "P\tincidente.tsv, „" $1 "”: " NF " coloane, trebuie 10"; next }
    { n++; for (i = 1; i <= 10; i++) if ($i ~ /^[[:space:]]*$/) print "P\tincidente.tsv, „" $1 "”: coloana " i " goala (pune -)"
      if ($1 !~ /^I[0-9]+$/ || ($1 in are)) print "P\tincidente.tsv: id „" $1 "” (I01, o singura data)"
      are[$1] = 1
      if ($2 !~ /^20[0-9][0-9]-[01][0-9]-[0-3][0-9]$/) print "P\tincidente.tsv, „" $1 "”: data „" $2 "”"
      if ($4 !~ /^(Grav|Mediu|Usor)$/) print "P\tincidente.tsv, „" $1 "”: gravitate „" $4 "”"
      if ($10 != "DESCHIS" && $10 != "INCHIS") print "P\tincidente.tsv, „" $1 "”: stare „" $10 "” (DESCHIS sau INCHIS)"
      if ($8 !~ /^[1-4]$/ && !($8 == "-" && $10 == "DESCHIS")) print "P\tincidente.tsv, „" $1 "”: nivelul reparatiei „" $8 "” (1-4; - doar la DESCHIS)"
      if ($9 != "-") { k = split($9, x, " "); for (i = 1; i <= k; i++) if (!(x[i] in te)) print "P\tincidente.tsv, „" $1 "”: proba „" x[i] "” nu e un test din teste-garda.sh" }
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

# ── pas257 (regulile 6 si 8): cititul, masurat — intrebarile si scorul cititorilor ─────
if python3 -I -B "$SCRIPT_DIR/citire.py" --verifica > "$W/r21.c" 2> "$W/r21.ce" && [ -s "$W/r21.c" ]; then cat "$W/r21.c"
else problema "[21] cititul nu s-a putut verifica: $(tail -n 1 "$W/r21.ce")"; fi
exit 0
