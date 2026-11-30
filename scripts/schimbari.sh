#!/bin/sh
# schimbari.sh — lentila pe schimbare: ce s-a schimbat de la o data, pe capitole, marcaje si registre
# (pas209, punctul (d)).
#
# A treia lentila din regula 38 (d), dupa capitol.sh si document.sh.  Citeste istoria git a
# fiecarui repo din documente.tsv si capitolele prin scripts/capitole.awk (acelasi cititor ca
# garda si indexul); doar CITESTE: nu schimba nicio pagina, niciun registru si niciun repo,
# nu face parte din garda.
#
#   sh ~/norgedan.github.io/scripts/schimbari.sh <AAAA-LL-ZZ> [<doc>]    ex.  2026-11-21  corpus-01
#
# Se compara, in fiecare repo, starea din ultimul commit de DINAINTEA datei (ora 00:00) cu
# HEAD; modificarile necomise nu se socotesc (se spune daca exista).  Arata:
#   - commiturile din interval, pe repo (cate; subiectele lor pentru repo-urile de continut)
#   - documentele schimbate: capitolele RO si NO noi, schimbate (textul), „marcaje” (textul la
#     fel, doar marcajele altfel) sau scoase (dupa ancora), cu
#     marcajele adaugate (+) si scoase (-) si verificarea la sursa de acum si de la
#     inceputul intervalului (capitole-verificate.tsv, pas211: „s-a schimbat dupa verificare”); un fisier schimbat fara niciun capitol schimbat se spune:
#     „doar in afara capitolelor” (antet, navigare, subsol)
#   - registrele: afirmatii.tsv (adaugate, scoase, starea schimbata), capitole-verificate.tsv
#     (adaugate, scoase, alt pas), capitole-subiecte.tsv (adaugate, scoase, schimbate)
# Santinele (iesire 2): data valida; fiecare repo e o clona git; capitole.awk citeste ambele
# versiuni ale fiecarui fisier schimbat.
# POSIX: sh (ksh pe OpenBSD), awk (one-true-awk), git, cmp, sort.  LC_ALL=C.

LC_ALL=C; export LC_ALL
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd) || exit 2
HUB=$(dirname "$SCRIPT_DIR")
RADACINA=$(dirname "$HUB")
HUBNAME=$(basename "$HUB")
MAN="$SCRIPT_DIR/documente.tsv"
BASE="https://norgedan.github.io"
TAB=$(printf '\t')

DATA=$1; DOAR=$2
case "$DATA" in
  [0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]) ;;
  *) echo "folosire: sh scripts/schimbari.sh <AAAA-LL-ZZ> [<doc>]   (ex. 2026-11-21 corpus-01)" >&2; exit 2 ;;
esac
echo "$DATA" | awk -F- '{ exit !($2 >= 1 && $2 <= 12 && $3 >= 1 && $3 <= 31) }' || {
  echo "schimbari.sh: data „$DATA” nu e o zi din calendar (luna 01-12, ziua 01-31)" >&2; exit 2; }
for f in "$MAN" "$SCRIPT_DIR/capitole.awk"; do
  [ -s "$f" ] || { echo "schimbari.sh: lipseste $f" >&2; exit 2; }
done
command -v git > /dev/null 2>&1 || { echo "schimbari.sh: lipseste git" >&2; exit 2; }
if [ -n "$DOAR" ]; then
  awk -F'\t' -v d="$DOAR" '!/^#/ && $1 == d { g = 1 } END { exit !g }' "$MAN" || {
    echo "schimbari.sh: niciun document „$DOAR” in documente.tsv" >&2; exit 2; }
fi
W=$(mktemp -d /tmp/schimbari.XXXXXX) || exit 2
trap 'rm -rf "$W"' EXIT
trap 'exit 2' INT TERM

# documentele: doc lang repo cale site
awk -F'\t' -v hub="$HUBNAME" -v doar="$DOAR" '
  /^#/ || NF < 7 { next }
  doar != "" && $1 != doar { next }
  { s = ($3 == hub) ? "" : $3 "/"
    print $1 "\tro\t" $3 "\t" $4 "\t" s $4
    print $1 "\tno\t" $3 "\t" $5 "\t" s $5 }' "$MAN" > "$W/f"
# repo-urile, o data fiecare, in ordinea manifestului (hub-ul primul: registrele stau in el)
{ echo "$HUBNAME"; cut -f3 "$W/f"; } | awk '!v[$0]++' > "$W/repos"

: > "$W/baza"
printf '\n  SCHIMBARI de la %s  (in fiecare repo: ultimul commit de dinainte de %s 00:00, fata de HEAD)\n\n  Commituri in interval:\n' "$DATA" "$DATA"
while IFS= read -r repo; do
  R="$RADACINA/$repo"
  git -C "$R" rev-parse --git-dir > /dev/null 2>&1 || { echo "schimbari.sh: $R nu e o clona git" >&2; exit 2; }
  b=$(git -C "$R" rev-list -1 --before="$DATA 00:00:00" HEAD) || exit 2
  printf '%s\t%s\n' "$repo" "${b:--}" >> "$W/baza"
  if [ -n "$b" ]; then n=$(git -C "$R" rev-list --count "$b..HEAD"); else n=$(git -C "$R" rev-list --count HEAD); fi
  printf '    %-16s %4s' "$repo" "$n"
  [ -z "$b" ] && printf '   (istoria incepe dupa %s: totul e nou)' "$DATA"
  [ -n "$(git -C "$R" status --porcelain --untracked-files=no)" ] && printf '   ATENTIE modificari necomise — nesocotite'
  printf '\n'
  if [ "$repo" != "$HUBNAME" ] && [ "$n" -gt 0 ]; then
    git -C "$R" log --format='%h %cs %s' ${b:+"$b..HEAD"} | sed 's/^/        /'
  fi
done < "$W/repos"

# o versiune a unui fisier, citita de capitole.awk:  ver <eticheta> <rev> <repo> <cale> <doc> <lang> <site>
ver() {
  mkdir -p "$W/$1/t" "$W/$1/u"; : > "$W/$1/cap"; : > "$W/$1/mk"; : > "$W/$1/lnk"
  if [ "$2" = "-" ] || ! git -C "$RADACINA/$3" cat-file -e "$2:$4" 2> /dev/null; then return 0; fi
  git -C "$RADACINA/$3" show "$2:$4" > "$W/$1/fis" || return 1
  awk -v doc="$5" -v lang="$6" -v site="$7" -v base="$BASE" -v capf="$W/$1/cap" -v mkf="$W/$1/mk" \
      -v tdir="$W/$1/t" -v udir="$W/$1/u" -v lnk="$W/$1/lnk" -f "$SCRIPT_DIR/capitole.awk" "$W/$1/fis"
}

: > "$W/rez"; : > "$W/doar"; : > "$W/schimbate"
while IFS="$TAB" read -r d lang repo cale site; do
  b=$(awk -F'\t' -v r="$repo" '$1 == r { print $2 }' "$W/baza")
  if [ "$b" != "-" ] && git -C "$RADACINA/$repo" diff --quiet "$b" HEAD -- "$cale"; then continue; fi
  echo "$d" >> "$W/schimbate"
  rm -rf "$W/v" "$W/n"
  ver v "$b" "$repo" "$cale" "$d" "$lang" "$site" || { echo "schimbari.sh: capitole.awk n-a putut citi $repo/$cale la $b" >&2; exit 2; }
  ver n HEAD "$repo" "$cale" "$d" "$lang" "$site" || { echo "schimbari.sh: capitole.awk n-a putut citi $repo/$cale la HEAD" >&2; exit 2; }
  # capitolele, dupa ancora: nou / schimbat / scos; marcajele +/-
  awk -F'\t' -v d="$d" -v lang="$lang" -v V="$W/v" -v N="$W/n" '
    FILENAME == V "/cap" { vp[$4] = $3; vo[++nv] = $4; next }
    FILENAME == V "/mk"  { if ($3 > 0) vm[$4] = vm[$4] " " $5; next }
    FILENAME == N "/mk"  { if ($3 > 0) nm[$4] = nm[$4] " " $5; next }
    FILENAME == N "/cap" { np[$4] = $3; no[++nn] = $4; next }
    END {
      for (i = 1; i <= nn; i++) { a = no[i]
        if (!(a in vp)) st = "nou"
        else { f1 = V "/t/" d "." lang "." vp[a]; f2 = N "/t/" d "." lang "." np[a]
               st = (system("cmp -s \"" f1 "\" \"" f2 "\"") == 0) ? "" : "schimbat"
               if (st == "" && vm[a] != nm[a]) st = "marcaje" }
        if (st == "") continue
        print d "\t" lang "\t" a "\t" st "\t" dif(nm[a], vm[a]) "\t" dif(vm[a], nm[a]) }
      for (i = 1; i <= nv; i++) { a = vo[i]; if (!(a in np)) print d "\t" lang "\t" a "\tscos\t-\t" dif(vm[a], "") }
    }
    function dif(x, y,   n, i, X, r, Y, m, j) {
      m = split(y, Y, " "); for (j = 1; j <= m; j++) inY[Y[j]] = 1
      n = split(x, X, " "); r = ""
      for (i = 1; i <= n; i++) if (!(X[i] in inY)) r = r (r == "" ? "" : " ") X[i]
      for (j = 1; j <= m; j++) delete inY[Y[j]]
      return (r == "" ? "-" : r) }' "$W/v/cap" "$W/v/mk" "$W/n/mk" "$W/n/cap" > "$W/r1" || exit 2
  if [ -s "$W/r1" ]; then cat "$W/r1" >> "$W/rez"; else printf '%s\t%s\n' "$d" "$lang" >> "$W/doar"; fi
done < "$W/f"

# registrele (hub): versiunea de la baza si cea de la HEAD
hb=$(awk -F'\t' -v r="$HUBNAME" '$1 == r { print $2 }' "$W/baza")
for reg in afirmatii.tsv capitole-verificate.tsv capitole-subiecte.tsv; do
  : > "$W/$reg.v"; : > "$W/$reg.n"
  [ "$hb" != "-" ] && git -C "$HUB" show "$hb:scripts/$reg" > "$W/$reg.v" 2> /dev/null
  git -C "$HUB" show "HEAD:scripts/$reg" > "$W/$reg.n" 2> /dev/null || { echo "schimbari.sh: lipseste scripts/$reg la HEAD" >&2; exit 2; }
done

awk -F'\t' -v W="$W" -v doar="$DOAR" -v NDOC="$(cut -f1 "$W/f" | sort -u | wc -l | tr -d ' ')" '
# registrul in ordinea randurilor lui: A[cheie] = valoare, O[1..n] = cheile; intoarce n
function rd(f, kc, vc, A, O,   l, c, k, n) {
  n = 0
  while ((getline l < f) > 0) { if (l ~ /^#/ || l == "") continue; split(l, c, "\t")
    k = (kc == 2) ? c[1] "#" c[2] : c[1]
    if (doar != "" && kc == 2 && c[1] != doar) continue
    A[k] = (vc == 0) ? c[3] "\t" c[4] "\t" c[5] : c[vc]; O[++n] = k }
  close(f); return n }
# lista scurtata: primele 20, apoi cate mai sunt
function adaug(s, x) { nl++; if (nl <= 20) return s " " x; return s }
function coada(s) { return s (nl > 20 ? " … (+" (nl - 20) ")" : "") }
function linie(eticheta, n, s) { printf "    %s: %d%s\n", eticheta, n, (n ? " —" coada(s) : "") }
BEGIN {
  ncvn = rd(W "/capitole-verificate.tsv.n", 2, 4, cvn, Ocvn)
  ncvv = rd(W "/capitole-verificate.tsv.v", 2, 4, cvv, Ocvv)
  while ((getline l < (W "/schimbate")) > 0) if (!(l in sch)) { sch[l] = 1; ns++ }
  while ((getline l < (W "/rez")) > 0) { split(l, c, "\t"); nr++; R[nr] = l; if (!(c[1] in vd)) { vd[c[1]] = 1; od[++nd] = c[1] } }
  while ((getline l < (W "/doar")) > 0) { split(l, c, "\t"); doarf[c[1]] = doarf[c[1]] " " toupper(c[2]); if (!(c[1] in vd)) { vd[c[1]] = 1; od[++nd] = c[1] } }

  printf "\n  Documente schimbate: %d din %d\n", ns + 0, NDOC
  for (q = 1; q <= nd; q++) { d = od[q]; printf "    %s\n", d
    for (i = 1; i <= nr; i++) { split(R[i], c, "\t"); if (c[1] != d) continue
      a = c[3]; v = ""
      if (c[2] == "ro") {
        v = ((d "#" a) in cvn) ? "verificat " cvn[d "#" a] : "datorie"
        v0 = ((d "#" a) in cvv) ? "verificat " cvv[d "#" a] : "datorie"
        v = v " (la inceput: " v0 ")" }
      m = ""; if (c[5] != "-") m = m "  marcaje adaugate: " c[5]; if (c[6] != "-") m = m "  marcaje scoase: " c[6]
      printf "      %s #%-20s %-9s%s%s\n", toupper(c[2]), a, c[4], (v != "" ? "  la sursa: " v : ""), m }
    if (d in doarf) printf "      doar in afara capitolelor:%s (antet, navigare, subsol)\n", doarf[d] }

  printf "\n  Registrele (scripts/)%s:\n", (doar != "" ? ", doar randurile lui " doar " unde au document" : "")
  if (doar == "") {
    nav = rd(W "/afirmatii.tsv.v", 1, 3, av, Oav); nan = rd(W "/afirmatii.tsv.n", 1, 3, an, Oan)
    n = 0; s = ""; nl = 0; for (i = 1; i <= nan; i++) { k = Oan[i]; if (!(k in av)) { s = adaug(s, k); n++ } }
    linie("afirmatii.tsv, adaugate", n, s)
    n = 0; s = ""; nl = 0; for (i = 1; i <= nav; i++) { k = Oav[i]; if (!(k in an)) { s = adaug(s, k); n++ } }
    linie("afirmatii.tsv, scoase", n, s)
    n = 0; s = ""; nl = 0; for (i = 1; i <= nan; i++) { k = Oan[i]; if ((k in av) && av[k] != an[k]) { s = adaug(s, k " (" av[k] " -> " an[k] ")"); n++ } }
    linie("afirmatii.tsv, cu starea schimbata", n, s)
  } else printf "    afirmatii.tsv: fara coloana de document — vezi marcajele de mai sus\n"
  n = 0; s = ""; nl = 0; for (i = 1; i <= ncvn; i++) { k = Ocvn[i]; if (!(k in cvv)) { s = adaug(s, k " (" cvn[k] ")"); n++ } }
  linie("capitole-verificate.tsv, adaugate", n, s)
  n = 0; s = ""; nl = 0; for (i = 1; i <= ncvv; i++) { k = Ocvv[i]; if (!(k in cvn)) { s = adaug(s, k); n++ } }
  linie("capitole-verificate.tsv, scoase", n, s)
  n = 0; s = ""; nl = 0; for (i = 1; i <= ncvn; i++) { k = Ocvn[i]; if ((k in cvv) && cvv[k] != cvn[k]) { s = adaug(s, k " (" cvv[k] " -> " cvn[k] ")"); n++ } }
  linie("capitole-verificate.tsv, reverificate (alt pas)", n, s)
  nsv = rd(W "/capitole-subiecte.tsv.v", 2, 0, sv, Osv); nsn = rd(W "/capitole-subiecte.tsv.n", 2, 0, sn, Osn)
  n = 0; s = ""; nl = 0; for (i = 1; i <= nsn; i++) { k = Osn[i]; if (!(k in sv)) { s = adaug(s, k); n++ } }
  linie("capitole-subiecte.tsv, adaugate", n, s)
  n = 0; s = ""; nl = 0; for (i = 1; i <= nsv; i++) { k = Osv[i]; if (!(k in sn)) { s = adaug(s, k); n++ } }
  linie("capitole-subiecte.tsv, scoase", n, s)
  n = 0; for (i = 1; i <= nsn; i++) { k = Osn[i]; if ((k in sv) && sv[k] != sn[k]) { o = sv[k]; x = sn[k]; gsub(/\t/, " | ", o); gsub(/\t/, " | ", x); sl[++n] = "      " k ": " o "  ->  " x } }
  printf "    capitole-subiecte.tsv, schimbate: %d%s\n", n, (n ? ":" : "")
  for (i = 1; i <= n && i <= 20; i++) print sl[i]
  if (n > 20) printf "      … (+%d)\n", n - 20
  printf "\n  Un capitol pe larg:  sh scripts/capitol.sh <doc#ancora>;  un document:  sh scripts/document.sh <doc>\n\n"
}' < /dev/null
