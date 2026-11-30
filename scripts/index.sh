#!/bin/sh
# index.sh — indexul generat al site-ului: capitolele si marcajele lor (pas203, punctul (c)).
#
# Un rand pe capitol, din cititorii comuni: capitolul din scripts/capitole.awk, marcajul
# dupa definitia din scripts/marcaje.awk.  Scriptul doar CITESTE: nu scrie nicio pagina si
# niciun registru, nu face parte din garda.  Pe el se vor sprijini lentilele (punctul (d)).
#
#   sh ~/norgedan.github.io/scripts/index.sh            tot indexul (TSV)
#   sh ~/norgedan.github.io/scripts/index.sh <doc>      doar un document (ex. corpus-04)
#
# Iesire, TAB intre coloane:  doc  limba  pozitie  ancora  nr-marcaje  id-uri  titlu
#   id-uri: separate prin spatiu, in ordinea din pagina; „-” cand capitolul n-are marcaje.
#   Marcajele din afara capitolelor (inainte de primul <h2>, dupa </main>) primesc
#   pozitia 0, ancora „-” si titlul „(in afara capitolelor)”, in ordinea paginilor (pas209:
#   nu in ordinea tabelei awk, care difera de la un awk la altul).
# Santinela: marcajele vazute de capitole.awk trebuie sa fie exact cele gasite de
# marcaje.awk, pagina cu pagina, in aceeasi ordine; altfel scriptul se opreste (iesire 2).
# POSIX: sh (ksh pe OpenBSD), awk (one-true-awk), sort, cmp.  LC_ALL=C.

LC_ALL=C; export LC_ALL
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd) || exit 2
HUB=$(dirname "$SCRIPT_DIR")
RADACINA=$(dirname "$HUB")
HUBNAME=$(basename "$HUB")
MAN="$SCRIPT_DIR/documente.tsv"
BASE="https://norgedan.github.io"
DOAR="$1"

for f in "$MAN" "$SCRIPT_DIR/capitole.awk" "$SCRIPT_DIR/marcaje.awk"; do
  [ -s "$f" ] || { echo "index.sh: lipseste $f" >&2; exit 2; }
done
W=$(mktemp -d /tmp/index.XXXXXX) || exit 2
trap 'rm -rf "$W"' EXIT
trap 'exit 2' INT TERM

# fisierele documentelor: doc lang repo cale site (ca in legaturi.sh)
awk -F'\t' -v hub="$HUBNAME" -v doar="$DOAR" '
  /^#/ || NF < 7 { next }
  doar != "" && $1 != doar { next }
  { s = ($3 == hub) ? "" : $3 "/"
    print $1 "\tro\t" $3 "\t" $4 "\t" s $4
    print $1 "\tno\t" $3 "\t" $5 "\t" s $5 }' "$MAN" > "$W/f"
[ -s "$W/f" ] || { echo "index.sh: niciun document${DOAR:+ cu numele $DOAR} in documente.tsv" >&2; exit 2; }

cat > "$W/mk.awk" <<'AWK'
BEGIN { RS = "\001" }
{ marcaje($0); for (k = 1; k <= MK_N; k++) print doc "\t" lang "\t" MK_ID[k] }
AWK

: > "$W/cap"; : > "$W/mkc"; : > "$W/mkm"
while IFS="$(printf '\t')" read -r doc lang repo cale site; do
  fis="$RADACINA/$repo/$cale"
  [ -f "$fis" ] || { echo "index.sh: lipseste $fis" >&2; exit 2; }
  awk -v doc="$doc" -v lang="$lang" -v site="$site" -v base="$BASE" \
      -v capf="$W/cap" -v mkf="$W/mkc" -f "$SCRIPT_DIR/capitole.awk" "$fis" || exit 2
  awk -v doc="$doc" -v lang="$lang" -f "$SCRIPT_DIR/marcaje.awk" -f "$W/mk.awk" "$fis" >> "$W/mkm" || exit 2
done < "$W/f"

# santinela: aceleasi marcaje, in aceeasi ordine, din ambii cititori
awk -F'\t' '{ print $1 "\t" $2 "\t" $5 }' "$W/mkc" > "$W/mkc3"
if ! cmp -s "$W/mkc3" "$W/mkm"; then
  echo "index.sh: capitole.awk si marcaje.awk nu vad aceleasi marcaje — oprit:" >&2
  diff "$W/mkm" "$W/mkc3" | sed -n '1,10p' >&2
  exit 2
fi

# un rand pe capitol; apoi marcajele din afara capitolelor, daca sunt
awk -F'\t' '
  FILENAME == ARGV[1] { k = $1 "\t" $2 "\t" $3; if (++n[k] == 1) { ids[k] = $5; ord[++no] = k } else ids[k] = ids[k] " " $5; next }
  { k = $1 "\t" $2 "\t" $3
    print $1 "\t" $2 "\t" $3 "\t" $4 "\t" (n[k] + 0) "\t" ((k in ids) ? ids[k] : "-") "\t" $5
    vazut[k] = 1 }
  END { for (i = 1; i <= no; i++) { k = ord[i]; if (!(k in vazut)) print k "\t-\t" n[k] "\t" ids[k] "\t(in afara capitolelor)" } }' \
  "$W/mkc" "$W/cap" > "$W/idx"
cat "$W/idx"
