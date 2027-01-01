#!/bin/sh
# 26-randuri.sh — regula [26] a garzii norgedan (pas252, C99): fiecare rand al site-ului are un nume.
# Auditul din 24 dec. 2026 (jurnal: audit-structura-continut-2026-12-24.md): garda cunostea 290 din
# 6.713 randuri.  Un inteles intors pe dos intr-un capitol neverificat (D1), un text NO contrar lui RO
# (D2) si un capitol necitit trecut „verificat” (D3) treceau cu „totul in regula”.
#
# Verificarea o face scripts/randuri.py --verifica (antetul lui spune registrul si limitele):
#   PROBLEMA  un rand din pagina, RO sau NO, cu alt text decat in scripts/randuri/DOC.tsv; un rand
#             schimbat sau nou, inca nehotarat; un FAPT sau o ESTIMARE fara dovada; o eticheta alta decat
#             in afirmatii.tsv; un capitol declarat verificat fara toate randurile hotarate; statusul
#             sau V8 din tinta.tsv ramase in urma starii socotite
#   ATENTIE   randurile nehotarate dinainte de pas252 (datoria)
# Lista de pornire (randuri/pornire.txt) spune ce era nehotarat la pas252.  E inghetata: suma ei sta
# AICI, sub sigiliul lui Bogdan, ca un text nou sa nu poata fi strecurat in datoria veche.
PORNIRE_SHA=9f78e633094197fc3818bdd74b6b827a42de80007b57ddafd4cabbec2cc67004
#
# Chemare:  sh 26-randuri.sh <scripts> <pregatire>.   Scrie in <pregatire> doar r26.*
SCRIPT_DIR=$1; W=$2
[ -d "$SCRIPT_DIR" ] && [ -d "$W" ] || { echo "utilizare: sh $0 <scripts> <pregatire>" >&2; exit 2; }
[ -s "$SCRIPT_DIR/lib.sh" ] || { echo "lipseste scripts/lib.sh (raportorii comuni)" >&2; exit 2; }
. "$SCRIPT_DIR/lib.sh"
P="$SCRIPT_DIR/randuri/pornire.txt"
if [ ! -s "$P" ]; then problema "lipseste scripts/randuri/pornire.txt — nu se stie ce era nehotarat la pas252"; exit 0; fi
if command -v sha256 > /dev/null 2>&1; then a=$(sha256 -q "$P"); else a=$(sha256sum "$P" | cut -d' ' -f1); fi
[ "$a" = "$PORNIRE_SHA" ] || problema "scripts/randuri/pornire.txt s-a schimbat — lista de pornire e inghetata (un text nou se hotaraste, nu se trece la datoria veche)"
if python3 -I -B "$SCRIPT_DIR/randuri.py" --verifica > "$W/r26.o" 2> "$W/r26.e" && [ -s "$W/r26.o" ]; then cat "$W/r26.o"
  # pas274 (P31): [18] si [26] numara aceleasi capitole neverificate (cand [18] a rulat)
  n18=$(cat "$W/cap18n" 2>/dev/null); n26=$(sed -n 's/^  OK .*NEVERIFICAT \([0-9][0-9]*\);.*/\1/p' "$W/r26.o")
  if [ -n "$n18" ] && [ -n "$n26" ] && [ "$n18" != "$n26" ]; then problema "capitole neverificate: $n18 dupa [18], $n26 dupa [26] — doua masuri ale aceluiasi lucru (un capitol citit de doi, cu randuri nehotarate?)"; fi
else problema "randurile nu s-au putut verifica: $(tail -n 1 "$W/r26.e")"; fi
exit 0
