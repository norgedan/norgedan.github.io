#!/bin/sh
# document.sh — lentila pe un document intreg: capitolele lui si tot ce stim despre ele, pe o pagina
# (pas208, punctul (d)).
#
# A doua lentila din regula 38 (d), dupa scripts/capitol.sh.  Construita pe indexul generat
# (scripts/index.sh), pe harta RO-NO (scripts/harta.awk), pe registre si pe iesirea lui
# scripts/legaturi.sh; doar CITESTE: nu schimba nicio pagina si niciun registru, nu face
# parte din garda.
#
#   sh ~/norgedan.github.io/scripts/document.sh <doc>      ex.  corpus-04
#
# Arata:
#   - titlurile RO si NO (documente.tsv), numarul de capitole, capitolele doar-NO
#   - marcajele: cate in RO, cate in NO, cate in afara capitolelor
#   - verificarea la sursa: cate capitole sunt in capitole-verificate.tsv si cate in datorie
#     (registrul; amprenta textului o verifica garda, in [18])
#   - un rand pe capitol RO: pozitia, ancora RO si NO, marcajele si daca perechea NO are
#     aceleasi (= / ALT), verificarea, subiectul declarat, trimiterile primite din alte documente,
#     semnalele din legaturi.sh (L3 L4 L6 L8 L10), titlul
#   - semnalele din legaturi.sh care privesc documentul, cu randul lor intreg
# Santinele (iesire 2): indexul (capitole.awk == marcaje.awk), legaturi.sh rulat pana la
# capat (cele 10 straturi), si numarul de orfani al documentului == cel din L6.
# Detaliile unui capitol:  sh scripts/capitol.sh <doc#ancora>
# POSIX: sh (ksh pe OpenBSD), awk (one-true-awk), sort.  LC_ALL=C.

LC_ALL=C; export LC_ALL
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd) || exit 2
HUB=$(dirname "$SCRIPT_DIR")
RADACINA=$(dirname "$HUB")
HUBNAME=$(basename "$HUB")
MAN="$SCRIPT_DIR/documente.tsv"
BASE="https://norgedan.github.io"
TAB=$(printf '\t')

case "$1" in
  ""|*"#"*|-*) echo "folosire: sh scripts/document.sh <doc>   (ex. corpus-04)" >&2; exit 2 ;;
esac
DOC=$1
for f in "$MAN" "$SCRIPT_DIR/index.sh" "$SCRIPT_DIR/capitole.awk" "$SCRIPT_DIR/harta.awk" \
         "$SCRIPT_DIR/legaturi.sh" "$SCRIPT_DIR/capitole-verificate.tsv" "$SCRIPT_DIR/capitole-subiecte.tsv"; do
  [ -s "$f" ] || { echo "document.sh: lipseste $f" >&2; exit 2; }
done
awk -F'\t' -v d="$DOC" '!/^#/ && $1 == d { g = 1 } END { exit !g }' "$MAN" || {
  echo "document.sh: niciun document „$DOC” in documente.tsv. Documentele:" >&2
  awk -F'\t' '!/^#/ && NF >= 7 { printf "  %s\n", $1 }' "$MAN" >&2
  exit 2
}
W=$(mktemp -d /tmp/document.XXXXXX) || exit 2
trap 'rm -rf "$W"' EXIT
trap 'exit 2' INT TERM

# 1. indexul documentului (cu santinela lui)
sh "$SCRIPT_DIR/index.sh" "$DOC" > "$W/idx" || exit 2
# 2. perechea RO-NO pe capitol (intrare harta.awk: doc lang poz ancora titlu)
awk -F'\t' -v OFS='\t' '$3 > 0 { print $1, $2, $3, $4, $7 }' "$W/idx" | awk -F'\t' -f "$SCRIPT_DIR/harta.awk" > "$W/map"
# 3. trimiterile din text ale tuturor documentelor RO (ca in capitol.sh)
awk -F'\t' -v hub="$HUBNAME" '
  /^#/ || NF < 7 { next }
  { s = ($3 == hub) ? "" : $3 "/"; print $1 "\tro\t" $3 "\t" $4 "\t" s $4 }' "$MAN" > "$W/f"
: > "$W/lnk"; : > "$W/capall"
mkdir -p "$W/t" "$W/u"
while IFS="$TAB" read -r d lang repo cale site; do
  fis="$RADACINA/$repo/$cale"
  [ -f "$fis" ] || { echo "document.sh: lipseste $fis" >&2; exit 2; }
  awk -v doc="$d" -v lang="$lang" -v site="$site" -v base="$BASE" -v capf="$W/capall" \
      -v tdir="$W/t" -v udir="$W/u" -v lnk="$W/lnk" -f "$SCRIPT_DIR/capitole.awk" "$fis" || exit 2
done < "$W/f"
# 4. legaturile: iesirea intreaga a lui legaturi.sh (iesire 1 = PROBLEMA, se arata mai jos)
sh "$SCRIPT_DIR/legaturi.sh" > "$W/leg" 2>&1
rc=$?
[ "$rc" -le 1 ] || { echo "document.sh: legaturi.sh s-a oprit (iesire $rc):" >&2; sed -n '1,10p' "$W/leg" >&2; exit 2; }
for L in L1 L2 L3 L4 L5 L6 L7 L8 L9 L10; do
  grep -q "^\[$L\] " "$W/leg" || { echo "document.sh: legaturi.sh n-a ajuns la stratul $L — oprit:" >&2; sed -n '1,10p' "$W/leg" >&2; exit 2; }
done
# semnalele documentului: SEM strat ancora-RO / DET strat antet rand / L6N numar
awk -v doc="$DOC" '
  function sem(w, a) {
    if (index(w, doc "#") == 1) { a = substr(w, length(doc) + 2); sub(/[:;,]+$/, "", a); if (a != "") print "SEM\t" L "\t" a }
  }
  /^\[L[0-9]+\] / { L = substr($1, 2, length($1) - 2); h = ""; next }
  /^  (OK|ATENTIE|PROBLEMA) / { h = $0; sub(/^  /, "", h); next }
  /^            / && L != "" {
    r = $0; sub(/^ +/, "", r)
    n = split(r, w, " ")
    if (L == "L6") { for (i = 1; i <= n; i++) if (w[i] ~ /^[^ ]+\([0-9]+\)$/ && index(w[i], doc "(") == 1) { x = substr(w[i], length(doc) + 2); sub(/\)$/, "", x); print "L6N\t" x } ; next }
    if (r ~ /^[^ ]+: [0-9]+ din [0-9]+ fara trimitere — /) {
      p = index(r, " — "); k = ""
      for (i = 1; i <= n; i++) if (index(w[i], doc "#") == 1) { k = k " " w[i]; sem(w[i]) }
      if (k != "") print "DET\t" L "\t" h "\t" substr(r, 1, index(r, ":")) k
      next
    }
    hit = 0
    for (i = 1; i <= n; i++) {
      if (index(w[i], doc "#") == 1) { hit = 1; sem(w[i]) }
      if (w[i] == "(" doc "):" || w[i] == "(" doc ")") { hit = 1; for (j = i + 1; j < n; j++) if (w[j] == "RO") { a = w[j + 1]; sub(/^#/, "", a); print "SEM\t" L "\t" a; break } }
    }
    if (hit) print "DET\t" L "\t" h "\t" r
  }' "$W/leg" > "$W/sem"

awk -F'\t' -v doc="$DOC" -v MAN="$MAN" -v CV="$SCRIPT_DIR/capitole-verificate.tsv" \
    -v CS="$SCRIPT_DIR/capitole-subiecte.tsv" -v MAP="$W/map" -v FF="$W/f" -v LK="$W/lnk" \
    -v CA="$W/capall" -v SEMF="$W/sem" -v LEGRC="$rc" '
BEGIN {
  while ((getline l < MAN) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); if (c[1] == doc) { col = c[2]; tro = c[6]; tno = c[7] } }
  while ((getline l < CV) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); if (c[1] == doc) { vp[c[2]] = c[4]; vd[c[2]] = c[5] } }
  while ((getline l < CS) > 0) { if (l ~ /^#/) continue; split(l, c, "\t")
    if (c[1] == doc) { sp[c[2]] = c[3]; ns = 0; if (c[4] != "-") ns = split(c[4], z, " "); ss[c[2]] = ns; sc[c[2]] = c[5]; areS[c[2]] = (c[3] != "-" || c[4] != "-") } }
  while ((getline l < MAP) > 0) { split(l, c, "\t")
    if (c[1] == "MAP") npos[c[3]] = c[4]
    else if (c[1] == "DOARNO") doarno = doarno " #" c[4]
    else if (c[1] == "NEPOTRIVIT") nepotrivit = 1 }
  while ((getline l < FF) > 0) { split(l, c, "\t"); pdoc[c[5]] = c[1] }
  while ((getline l < CA) > 0) { split(l, c, "\t"); can[c[1] "\t" c[3]] = c[4] }
  # trimiteri primite din ALTE documente (definitia din L6), capitole sursa distincte
  while ((getline l < LK) > 0) { split(l, c, "\t")
    td = (c[4] in pdoc) ? pdoc[c[4]] : ""
    if (td == doc && c[5] != "" && c[1] != doc) { k = c[5] "\t" c[1] "#" can[c[1] "\t" c[3]]; if (!(k in vz)) { vz[k] = 1; prim[c[5]]++ } } }
  while ((getline l < SEMF) > 0) { split(l, c, "\t")
    if (c[1] == "SEM") { k = c[3] "\t" c[2]; if (!(k in sv)) { sv[k] = 1; semn[c[3]] = semn[c[3]] (semn[c[3]] == "" ? "" : " ") c[2] } }
    else if (c[1] == "L6N") l6n = c[2] + 0
    else if (c[1] == "DET") { nd++; dl[nd] = c[2]; dh[nd] = c[3]; dr[nd] = c[4] } }
}
$2 == "ro" && $3 > 0 { nr++; P[nr] = $3; A[$3] = $4; M[$3] = $5; I[$3] = $6; T[$3] = $7; mro += $5; next }
$2 == "no" && $3 > 0 { nn++; NA[$3] = $4; NI[$3] = $6; mno += $5; next }
$3 == 0 { if ($2 == "ro") afro += $5; else afno += $5 }
END {
  printf "\n  DOCUMENTUL  %s   (colectia %s)\n  RO  %s\n  NO  %s\n", doc, col, tro, tno
  printf "\n  Capitole: %d RO, %d NO", nr, nn
  if (doarno != "") printf " (doar in NO:%s — sarite la pereche)", doarno
  printf "\n"
  if (nepotrivit) printf "  ATENTIE  harta.awk nu poate pune capitolele RO si NO fata in fata (NEPOTRIVIT)\n"
  printf "  Marcaje de afirmatie: %d in RO, %d in NO", mro, mno
  if (afro + afno > 0) printf "; in afara capitolelor: %d RO, %d NO", afro, afno
  printf "\n"
  for (i = 1; i <= nr; i++) if (A[P[i]] in vp) nv++
  printf "  Verificate la sursa (capitole-verificate.tsv): %d din %d; in datorie: %d\n", nv, nr, nr - nv

  printf "\n  %-3s  %-20s %-20s %-4s %-3s %-9s %-30s %-4s %-4s %-14s %s\n", "poz", "ancora RO", "ancora NO", "marc", "NO", "verificat", "subiect (cum)", "prim", "orf", "semnale", "titlu RO"
  for (i = 1; i <= nr; i++) {
    p = P[i]; a = A[p]; q = (p in npos) ? npos[p] : ""
    na = (q != "") ? NA[q] : "—"
    if (q == "") pn = "?"; else pn = (NI[q] == I[p]) ? "=" : "ALT"
    if (pn == "ALT") dif = dif "\n    #" a ": RO " I[p] "  |  NO #" na ": " NI[q]
    v = (a in vp) ? vp[a] : "datorie"
    if (a in sp) { s = (sp[a] == "-") ? "sinteza" : sp[a]; if (ss[a] > 0) s = s "+" ss[a]; s = s " (" (sc[a] == "citit" ? "citit" : "prov") ")" } else s = "— (nedeclarat)"
    o = (!(a in areS) || !areS[a]) && !(a in prim) ? "da" : ""
    if (o == "da") norf++
    printf "  %-3s  %-20s %-20s %-4s %-3s %-9s %-30s %-4s %-4s %-14s %s\n", p, a, na, M[p], pn, v, s, prim[a] + 0, o, (a in semn ? semn[a] : ""), T[p]
  }
  if (dif != "") printf "\n  Perechi cu alte marcaje in NO (ALT):%s\n", dif

  printf "\n  Semnalele din legaturi.sh pentru %s", doc
  if (LEGRC == 1) printf "  (legaturi.sh are PROBLEMA — vezi: sh scripts/legaturi.sh)"
  printf ":\n"
  if (nd == 0) printf "    niciunul\n"
  for (i = 1; i <= nd; i++) {
    if (dl[i] != dl[i - 1] || dh[i] != dh[i - 1]) printf "    [%s] %s\n", dl[i], dh[i]
    printf "          %s\n", dr[i]
  }
  printf "  (antetul e al intregului site; randurile sunt doar ale acestui document)\n"
  printf "\n  Orfani (L6: fara subiect declarat si fara trimiteri primite din alte documente): %d\n", norf
  printf "  Un capitol pe larg:  sh scripts/capitol.sh %s#<ancora>\n\n", doc
  if (norf != l6n + 0) { printf "document.sh: santinela — %d orfani numarati aici, %d in L6 (legaturi.sh) — oprit\n", norf, l6n > "/dev/stderr"; exit 2 }
}' "$W/idx"
