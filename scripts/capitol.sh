#!/bin/sh
# capitol.sh — lentila pe un capitol: tot ce stim despre el, pe o pagina (pas204, punctul (d)).
#
# Prima lentila din regula 38 (d).  Construita pe indexul generat (scripts/index.sh) si pe
# registre; doar CITESTE: nu schimba nicio pagina si niciun registru, nu face parte din garda.
#
#   sh ~/norgedan.github.io/scripts/capitol.sh <doc#ancora>     ex.  corpus-04#israel
#
# Ancora e cea RO (aceeasi ca in capitole-verificate.tsv, capitole-subiecte.tsv si in
# garda); perechea NO o da scripts/harta.awk.  Arata:
#   - titlul RO si NO, pozitia
#   - afirmatiile marcate: eticheta si starea (afirmatii.tsv), sursele pe niveluri si cine
#     le-a citit (surse.tsv), subiectul (afirmatii-subiecte.tsv); daca perechea NO are
#     alte marcaje decat RO, o spune
#   - verificarea la sursa a capitolului (capitole-verificate.tsv) sau datoria
#   - subiectele declarate (capitole-subiecte.tsv) si temele care locuiesc aici (subiecte.tsv)
#   - trimiterile din text: spre ce capitole trimite, ce capitole trimit aici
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
  *?#?*) DOC=${1%%#*}; ANC=${1#*#} ;;
  *) echo "folosire: sh scripts/capitol.sh <doc#ancora>   (ex. corpus-04#israel)" >&2; exit 2 ;;
esac
for f in "$MAN" "$SCRIPT_DIR/index.sh" "$SCRIPT_DIR/capitole.awk" "$SCRIPT_DIR/harta.awk" \
         "$SCRIPT_DIR/afirmatii.tsv" "$SCRIPT_DIR/surse.tsv" "$SCRIPT_DIR/afirmatii-subiecte.tsv" \
         "$SCRIPT_DIR/capitole-verificate.tsv" "$SCRIPT_DIR/capitole-subiecte.tsv" "$SCRIPT_DIR/subiecte.tsv"; do
  [ -s "$f" ] || { echo "capitol.sh: lipseste $f" >&2; exit 2; }
done
W=$(mktemp -d /tmp/capitol.XXXXXX) || exit 2
trap 'rm -rf "$W"' EXIT
trap 'exit 2' INT TERM

# indexul documentului (cu santinela lui: capitole.awk si marcaje.awk vad aceleasi marcaje)
sh "$SCRIPT_DIR/index.sh" "$DOC" > "$W/idx" || exit 2
awk -F'\t' -v a="$ANC" '$2 == "ro" && $4 == a' "$W/idx" > "$W/ro"
if [ ! -s "$W/ro" ]; then
  echo "capitol.sh: $DOC nu are un capitol RO cu ancora „$ANC”. Ancorele RO ale lui $DOC:" >&2
  awk -F'\t' '$2 == "ro" && $3 > 0 { printf "  %s#%s\n", $1, $4 }' "$W/idx" >&2
  exit 2
fi
RPOS=$(cut -f3 "$W/ro")
# perechea NO, prin harta.awk (intrare: doc lang poz ancora titlu)
awk -F'\t' -v OFS='\t' '$3 > 0 { print $1, $2, $3, $4, $7 }' "$W/idx" | awk -F'\t' -f "$SCRIPT_DIR/harta.awk" \
  | awk -F'\t' -v r="$RPOS" '$1 == "MAP" && $3 == r { print $4 }' > "$W/npos"
NPOS=$(cat "$W/npos")
[ -n "$NPOS" ] && awk -F'\t' -v p="$NPOS" '$2 == "no" && $3 == p' "$W/idx" > "$W/no" || : > "$W/no"

# trimiterile din text ale tuturor documentelor (RO): doc lang poz cale ancora
awk -F'\t' -v hub="$HUBNAME" '
  /^#/ || NF < 7 { next }
  { s = ($3 == hub) ? "" : $3 "/"; print $1 "\tro\t" $3 "\t" $4 "\t" s $4 }' "$MAN" > "$W/f"
: > "$W/lnk"; : > "$W/capall"
mkdir -p "$W/t" "$W/u"
while IFS="$TAB" read -r d lang repo cale site; do
  fis="$RADACINA/$repo/$cale"
  [ -f "$fis" ] || { echo "capitol.sh: lipseste $fis" >&2; exit 2; }
  awk -v doc="$d" -v lang="$lang" -v site="$site" -v base="$BASE" -v capf="$W/capall" \
      -v tdir="$W/t" -v udir="$W/u" -v lnk="$W/lnk" -f "$SCRIPT_DIR/capitole.awk" "$fis" || exit 2
done < "$W/f"

awk -F'\t' -v doc="$DOC" -v anc="$ANC" -v rpos="$RPOS" -v npos="$NPOS" \
    -v AF="$SCRIPT_DIR/afirmatii.tsv" -v SR="$SCRIPT_DIR/surse.tsv" -v AS="$SCRIPT_DIR/afirmatii-subiecte.tsv" \
    -v CV="$SCRIPT_DIR/capitole-verificate.tsv" -v CS="$SCRIPT_DIR/capitole-subiecte.tsv" \
    -v SB="$SCRIPT_DIR/subiecte.tsv" -v FF="$W/f" -v CA="$W/capall" -v LK="$W/lnk" -v NO="$W/no" '
BEGIN {
  while ((getline l < AF) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); et[c[1]] = c[2]; st[c[1]] = c[3]; rv[c[1]] = c[8] }
  while ((getline l < SR) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); ns[c[1] "\t" c[2]]++; if (!index(" " cine[c[1]] " ", " " c[5] " ")) cine[c[1]] = cine[c[1]] (cine[c[1]] == "" ? "" : " ") c[5] }
  while ((getline l < AS) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); asp[c[1]] = c[2] }
  while ((getline l < SB) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); sbt[c[1]] = c[2]; if (c[4] != "-") casa[c[4]] = casa[c[4]] " " c[1] }
  while ((getline l < CV) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); if (c[1] == doc && c[2] == anc) { vpas = c[4]; vdata = c[5]; vnota = c[8] } }
  while ((getline l < CS) > 0) { if (l ~ /^#/) continue; split(l, c, "\t"); if (c[1] == doc && c[2] == anc) { spr = c[3]; ssec = c[4]; scum = c[5] } }
  while ((getline l < FF) > 0) { split(l, c, "\t"); pdoc[c[5]] = c[1] }
  while ((getline l < CA) > 0) { split(l, c, "\t"); can[c[1] "\t" c[3]] = c[4]; cap[c[1] "\t" c[4]] = c[3] }
  if ((getline l < NO) > 0) { split(l, c, "\t"); ntit = c[7]; nanc = c[4]; nids = c[6] }
}
{ titlu = $7; nr = $5; ids = $6 }
END {
  printf "\n  CAPITOLUL  %s#%s   (pozitia %s", doc, anc, rpos
  if (npos != "") printf "; NO: pozitia %s, #%s", npos, nanc
  printf ")\n  RO  %s\n", titlu
  if (npos != "") printf "  NO  %s\n", ntit; else printf "  NO  — fara pereche (harta.awk)\n"

  printf "\n  Afirmatii marcate: %d\n", nr
  if (nr > 0) {
    n = split(ids, I, " ")
    for (i = 1; i <= n; i++) {
      id = I[i]; e = (id in et) ? et[id] : "?"; s = (id in st) ? st[id] : "NU E IN REGISTRU"
      src = ""; if (ns[id "\tP"]) src = src " " ns[id "\tP"] "P"; if (ns[id "\tS"]) src = src " " ns[id "\tS"] "S"; if (ns[id "\tT"]) src = src " " ns[id "\tT"] "T"
      if (src == "") src = " fara surse"
      r = (id in rv && rv[id] != "-") ? "  reverifica " rv[id] : ""
      printf "    %-28s %-12s %-12s surse:%s%s%s%s\n", id, e, s, src, (cine[id] != "" ? " (citite de: " cine[id] ")" : ""), r, ((id in asp) ? "  subiect: " asp[id] : "")
    }
  }
  if (npos != "") {
    if (nids == ids || (nids == "-" && nr == 0)) printf "    perechea NO: aceleasi marcaje, in aceeasi ordine\n"
    else printf "    perechea NO: ALTE marcaje — NO: %s\n", nids
  }

  printf "\n  Verificat la sursa: "
  if (vpas != "") printf "da — %s, %s; %s\n", vpas, vdata, vnota
  else printf "NU — capitolul e in datorie (garda [18]); afirmatiile marcate sunt verificate separat\n"

  printf "\n  Subiecte declarate: "
  if (spr == "") printf "niciunul (capitole-subiecte.tsv)\n"
  else {
    printf "principal %s", spr; if (spr in sbt) printf " (%s)", sbt[spr]
    if (ssec != "-") printf "; secundare %s", ssec
    printf "; %s\n", scum
  }
  t = casa[doc "#" anc] casa[doc]
  if (t != "") printf "  Casa temei:%s\n", t

  # trimiterile din text (RO); semnele de dovada (dovezi.html) se numara separat
  nd = 0; no = 0; ni = 0
  while ((getline l < LK) > 0) {
    split(l, c, "\t")
    if (c[4] == "dovezi.html") { if (c[1] == doc && c[3] == rpos) nd++; continue }
    td = (c[4] in pdoc) ? pdoc[c[4]] : ""
    ta = c[5]; if (td != "" && ta == "") ta = "(inceputul documentului)"
    if (c[1] == doc && c[3] == rpos) {
      k = (td != "" ? td "#" ta : c[4] (c[5] != "" ? "#" c[5] : ""))
      if (!(k in vo)) { vo[k] = 1; out[++no] = k }
    }
    if (td == doc && c[5] == anc && !(c[1] == doc && c[3] == rpos)) {
      k = c[1] "#" can[c[1] "\t" c[3]]
      if (!(k in vi)) { vi[k] = 1; inn[++ni] = k }
    }
  }
  printf "\n  Trimite spre (%d):\n", no
  for (i = 1; i <= no; i++) printf "    %s\n", out[i]
  printf "  Primeste trimiteri de la (%d):\n", ni
  for (i = 1; i <= ni; i++) printf "    %s\n", inn[i]
  printf "  Semne de dovada ↗ spre dovezi.html: %d\n\n", nd
}' "$W/ro"
