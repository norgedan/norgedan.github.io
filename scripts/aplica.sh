#!/bin/sh
# aplica.sh — aplica un patch livrat de Claude, cu toate verificarile, FARA commit (pas102).
#
#   sh ~/norgedan.github.io/scripts/aplica.sh ~/norgedan.github.io /home/bogdan/Downloads/pas102-hub.patch SHA256
#
# Face, in ordine, exact pasii procedurii manuale si se opreste la primul care nu trece:
#   1. amprenta sha256 a fisierului == cea din discutie (al treilea argument)
#   2. arborele repo-ului e curat (git status --short gol)
#   3. git apply --check, apoi git apply (o singura data); pas213: un patch care se aplica doar
#      invers e DEJA APLICAT si se spune ca atare
#   4. git add -A, apoi git diff --cached --raw comparat cu randurile „# raw: ” din antetul
#      patch-ului (textul dinaintea primului „diff --git”, pe care git apply il ignora)
# pas181: intre 1 si 2, liniile ADAUGATE de patch sunt citite cu tiparele garzii
# (scripts/injectii.sh): un caracter invizibil opreste totul, inainte sa se schimbe ceva;
# frazele adresate masinilor si literele din alfabete amestecate sunt aratate (ATENTIE),
# cu fisierul si randul din patch - de citit inainte de commit.  Un patch care schimba
# chiar tiparele sau testele lor le contine legitim: atunci ATENTIE e de asteptat.
# pas265 (P7b, I20): un patch care aduce un rest de lucru (__pycache__, .pyc, .bak ...) sau un binar in
# afara de arhivele jurnalului (citiri/*.tar.gz) si de og.png se opreste, inainte sa se schimbe ceva; fisierele
# noi si cele sterse sunt aratate separat (1d), ca un fisier strain sa nu se piarda printre celelalte.
# Commit-ul si push-ul raman ale lui Bogdan: scriptul doar pregateste si spune ce a vazut.
# Portabil POSIX: OpenBSD (sha256 -q) si Linux (sha256sum).
# pas254 (C100, D4): un patch care scrie in numele omului — „bogdan” la cine a citit sau a hotarat,
# „aprobat” la un efect sau la un subiect — se opreste, cu lista.  Daca le-ai hotarat chiar tu, aceeasi
# comanda se da din nou cu  --om N  la sfarsit, N = numarul lor din lista.
{ [ $# -eq 3 ] || { [ $# -eq 5 ] && [ "$4" = --om ]; }; } || { echo "utilizare: sh $0 <repo> <patch> <sha256> [--om N]" >&2; exit 2; }
om=${5:-0}
r=$1; p=$2; h=$3
case $p in /*) ;; *) p=$(pwd)/$p ;; esac
# pas135: a doua oara (pas108, pas134) s-a dat numele repo-ului in loc de cale.  Nu ghicim
# (refuzul e mai sigur), dar spunem calea exacta, daca exista langa hub.
if [ ! -d "$r/.git" ]; then
  echo "NU: $r nu e un repo git"
  sd=$(cd "$(dirname "$0")" && pwd); rd=$(dirname "$(dirname "$sd")")
  case $r in /*) ;; *) [ -d "$rd/$r/.git" ] && echo "    primul argument e calea completa: $rd/$r" ;; esac
  exit 1
fi
[ -f "$p" ] || { echo "NU: lipseste $p"; exit 1; }
if command -v sha256 >/dev/null 2>&1; then s=$(sha256 -q "$p")
else s=$(sha256sum "$p" | cut -d' ' -f1); fi
if [ "$s" != "$h" ]; then
  echo "NU: amprenta difera — fisierul nu e cel din discutie"
  echo "    asteptata: $h"; echo "    a fisierului: $s"; exit 1
fi
echo "ok   1. amprenta sha256"
# pas181: liniile adaugate, citite inainte de aplicare
sd=$(cd "$(dirname "$0")" && pwd)
[ -s "$sd/injectii.sh" ] || { echo "NU: lipseste $sd/injectii.sh (tiparele) — nu pot citi patch-ul inainte de aplicare"; exit 1; }
. "$sd/injectii.sh"
tm=$(mktemp -d "${TMPDIR:-/tmp}/aplica.XXXXXX") || { echo "NU: nu pot crea un director temporar"; exit 1; }
trap 'rm -rf "$tm"' EXIT
# adaugat: textul liniilor „+” (fara „+”); harta: fisierul si randul din patch, pe acelasi numar de rand
LC_ALL=C awk -v A="$tm/adaugat" -v H="$tm/harta" '
  /^diff --git / { d = 1; next }
  d && /^\+\+\+ / { f = substr($0, 5); sub(/^b\//, "", f); next }
  d && /^\+/ { print substr($0, 2) > A; print f "\t" NR > H }' "$p"
if [ -s "$tm/adaugat" ]; then
  inj_invpat "$tm/invpat"
  LC_ALL=C grep -n -F -f "$tm/invpat" "$tm/adaugat" | cut -d: -f1 > "$tm/inv"
  if [ -s "$tm/inv" ]; then
    echo "NU: patch-ul adauga caractere invizibile (zero-width, bidi, BOM sau etichete Unicode) — nimic nu s-a schimbat:"
    while IFS= read -r n; do sed -n "${n}p" "$tm/harta" | awk -F'\t' '{ print "    " $1 ", randul " $2 " din patch" }'; done < "$tm/inv"
    exit 1
  fi
  inj_fraze "$tm/adaugat" | sed 's/.*://' > "$tm/fr"
  inj_amestec "$tm/adaugat" | cut -d: -f2 >> "$tm/fr"
  # pas221: litere latite (fullwidth) si U+FE0F dupa o litera - arata ca textul obisnuit
  inj_latite "$tm/adaugat" | sed 's/.*://' >> "$tm/fr"
  inj_vs16 "$tm/adaugat" | sed 's/.*://' >> "$tm/fr"
  if [ -s "$tm/fr" ]; then
    echo "ATENTIE: linii adaugate cu fraze adresate masinilor, litere din alfabete amestecate, litere latite sau U+FE0F dupa o litera — citeste-le inainte de commit:"
    sort -n -u "$tm/fr" | while IFS= read -r n; do sed -n "${n}p" "$tm/harta" | awk -F'\t' '{ print "    " $1 ", randul " $2 " din patch" }'; done
  else
    echo "ok   1b. liniile adaugate: niciun caracter invizibil, nicio fraza adresata masinilor"
  fi
else
  echo "ok   1b. patch-ul nu adauga linii"
fi
# pas265: fisierele patch-ului: N nou, S sters, M schimbat; B in fata = binar
LC_ALL=C awk '
  function scrie() { if (f != "") print s "\t" f }
  /^diff --git / { scrie(); f = $0; sub(/^.* "?b\//, "", f); sub(/"$/, "", f); s = "M"; next }
  f != "" && /^new file mode / { s = "N"; next }
  f != "" && /^deleted file mode / { s = "S"; next }
  f != "" && (/^GIT binary patch$/ || /^Binary files /) { s = "B" s }
  END { scrie() }' "$p" > "$tm/fis"
[ -s "$tm/fis" ] || { echo "NU: patch-ul nu are niciun fisier („diff --git”) — nimic de aplicat"; exit 1; }
cut -f2 "$tm/fis" | grep -E -e "$REST_LUCRU" | sed 's/^/    rest de lucru: /' > "$tm/strain"
grep '^B' "$tm/fis" | cut -f2 | grep -v -E '^citiri/[^/]*\.tar\.gz$|^og\.png$' | sed 's/^/    binar neasteptat: /' >> "$tm/strain"
if [ -s "$tm/strain" ]; then
  echo "NU: patch-ul are fisiere care nu au ce cauta in repo — nimic nu s-a schimbat; spune-i lui Claude:"; cat "$tm/strain"; exit 1
fi
if grep -q -E '^B?[NS]' "$tm/fis"; then
  echo "ok   1d. niciun rest de lucru; fisiere noi sau sterse, de comparat cu discutia:"
  awk -F'\t' '$1 ~ /N$/ { print "       NOU    " $2 } $1 ~ /S$/ { print "       STERS  " $2 }' "$tm/fis"
else echo "ok   1d. niciun rest de lucru, niciun fisier nou sau sters"; fi
LC_ALL=C awk -F'\t' '
  function om(f, s,   c, n) { n = split(s, c, "\t")
    if (f ~ /scripts\/surse(-randuri)?\.tsv$/ && n == 6 && c[5] != "claude") return c[1] "\t" c[3] "\t" c[5] "\t" c[6]
    if (f ~ /scripts\/randuri\/[^\/]*\.tsv$/ && n == 6 && c[6] ~ /:/ && c[6] !~ /:(claude|masina)$/) return c[2] "\t" c[3] "\t" c[4] "\t" c[6]
    if (f ~ /scripts\/verdicte\.tsv$/ && n == 7 && c[6] == "bogdan") return c[1] "\t" c[4] "\t" c[7] "\tbogdan"   # pas266
    if (f ~ /scripts\/efecte\.tsv$/ && n == 7 && c[6] == "aprobat") return c[1] "\t" c[2] "\t" c[3] "\taprobat"
    if (f ~ /scripts\/scrieri\.tsv$/ && n == 6 && c[6] == "bogdan") return "SCRIERE\t" c[2] " -> " c[3] "\t" c[5] "\tbogdan"   # pas275
    # pas276 (P48): listele care linistesc garda; un rand in plus sau in minus se arata
    if (f ~ /scripts\/(certitudini|certitudini-ok|retrase)\.txt$/ || f ~ /scripts\/domenii-primare\.tsv$/) return "LISTA CARE LINISTESTE GARDA\t" s
    if (f ~ /scripts\/iesite\.tsv$/ && n == 4) return "IESIT DIN REGISTRU\t" c[1] "\t" c[2] "\t" c[4]   # pas269
    if (f ~ /scripts\/cititori\.tsv$/ && n == 4 && c[2] == "om") return "CITITOR OM\t" c[1] "\t" c[3] "\t" c[4]
    if (f ~ /scripts\/idei\.tsv$/ && c[n] == "aprobat") return c[1] "\t" c[2] "\t-\taprobat"   # pas260: ideea unui capitol
    if (f ~ /scripts\/afirmatii-subiecte\.tsv$/ && c[n] == "aprobat") return c[1] "\t" c[2] "\t" c[3] "\taprobat"
    return "" }
  /^diff --git / { d = 1; f = ""; next }
  d && /^\+\+\+ / { f = $0; sub(/^\+\+\+ (b\/)?/, "", f); next }
  d && /^--- / { next }
  d && /^[-+][^#]/ && f ~ /scripts\/(erori|incidente|citiri|verdicte|lectii|intrebari|cititori)\.tsv$/ { l = substr($0, 2)
    ni = split(l, c, "\t"); z = f; sub(/^.*\//, "", z)
    if (z == "incidente.tsv" && ni == 10) { l = c[1]; for (i = 2; i <= 6; i++) l = l " | " c[i]
      if (c[4] == "Grav" && c[10] == "DESCHIS" && /^-/) gv[z ": " c[1]] = 1
      if (c[4] == "Grav" && c[10] == "INCHIS" && /^[+]/) gn[z ": " c[1]] = "proba " c[9] }
    gsub(/\t/, " | ", l); if (/^-/) sr[z ": " l]++; else ar[z ": " l]++ }
  d && /^[-+][^#]/ && f ~ /scripts\/tinta\.tsv$/ { ni = split(substr($0, 2), c, "\t")
    if (ni == 9 && /^-/ && c[9] == "Grav" && c[4] ~ /^(DESCHIS|DE_FACUT|UNIT)$/) { gv["tinta.tsv: " c[1]] = 1; gn["tinta.tsv: " c[1]] = (("tinta.tsv: " c[1]) in gp) ? gp["tinta.tsv: " c[1]] : "rand scos"; if (gn["tinta.tsv: " c[1]] == "deschis") { delete gv["tinta.tsv: " c[1]]; delete gn["tinta.tsv: " c[1]] } }
    if (ni == 9 && /^[+]/) { kt = "tinta.tsv: " c[1]; st = (c[9] == "Grav" && c[4] ~ /^(DESCHIS|DE_FACUT|UNIT)$/) ? "deschis" : c[4] " | " substr(c[5], 1, 110)
      gp[kt] = st; if (kt in gv) { if (st == "deschis") { delete gv[kt]; delete gn[kt] } else gn[kt] = st } } }
  # pas276 (P56): cod nou intr-o pagina sau in asculta.js
  d && /^[+]/ && (f ~ /\.js$/ || (f ~ /\.html$/ && tolower($0) ~ /<(script|iframe|object|embed|frame|base|form)[ >]/)) { a[++n] = f SUBSEP "COD IN PAGINA\t" substr($0, 2, 120) }
  d && /^-[^#]/ && f ~ /scripts\/(certitudini|certitudini-ok|retrase)\.txt$|scripts\/domenii-primare\.tsv$/ { a[++n] = f SUBSEP "SCOS DIN LISTA CARE LINISTESTE GARDA\t" substr($0, 2); next }
  d && /^[-+]/ { k = om(f, substr($0, 2)); if (k == "") next
    if (substr($0, 1, 1) == "-") v[f SUBSEP k]++; else { a[++n] = f SUBSEP k } }
  # pas267 (Z2): registrele raului doar cresc; un rand scos sau schimbat, un punct Grav inchis si un incident
  # Grav inchis se arata la fel, si trec doar cu --om
  END { for (k in sr) if (sr[k] > ar[k]) print "STERS SAU SCHIMBAT " substr(k, 1, 170)
        for (k in gv) if (k in gn) print "PUNCT GRAV INCHIS " k " | " gn[k]
        for (i = 1; i <= n; i++) { if (v[a[i]] > 0) { v[a[i]]--; continue } split(a[i], x, SUBSEP); gsub(/\t/, " | ", x[2]); print x[1] ": " substr(x[2], 1, 150) } }' "$p" > "$tm/om"
nom=$(wc -l < "$tm/om" | tr -d ' ')
if [ "$nom" != "$om" ]; then
  if [ "$nom" -gt 0 ]; then
    echo "NU: patch-ul scrie $nom randuri in numele omului sau atinge registrele raului — nimic nu s-a schimbat:"; head -n 40 "$tm/om" | sed 's/^/    /'
    echo "    Le-ai citit sau aprobat chiar tu? Aceeasi comanda, cu  --om $nom  la sfarsit.  Altfel spune-i lui Claude."
  else echo "NU: --om $om, dar patch-ul nu scrie nimic in numele omului"; fi
  exit 1
fi
[ "$nom" -gt 0 ] && echo "ok   1c. $nom randuri in numele omului, confirmate cu --om"
if [ -n "$(git -C "$r" status --short)" ]; then
  echo "NU: $r are modificari necomise — te opresti si spui:"; git -C "$r" status --short; exit 1
fi
echo "ok   2. arbore curat"
# pas213: un patch deja aplicat (comenzile unui pas rulate a doua oara) se spune ca atare
if ! git -C "$r" apply --check "$p" 2> "$tm/check"; then
  if git -C "$r" apply --reverse --check "$p" 2> /dev/null; then
    echo "NU: patch-ul e DEJA APLICAT in $r (se aplica doar invers) — nimic nu s-a schimbat; vezi: git -C $r log -3 --oneline"
  else
    cat "$tm/check"; echo "NU: patch-ul nu se aplica (git apply --check) — nimic nu s-a schimbat"
  fi
  exit 1
fi
git -C "$r" apply "$p" || { echo "NU: git apply a esuat"; exit 1; }
git -C "$r" add -A
echo "ok   3. aplicat"
asteptat=$(sed -n 's/^# raw: //p' "$p")
efectiv=$(git -C "$r" diff --cached --raw)
if [ -z "$asteptat" ]; then
  echo "ATENTIE: patch-ul nu are randuri „# raw:” — compara de mana cu discutia:"; echo "$efectiv"; exit 1
fi
if [ "$asteptat" != "$efectiv" ]; then
  echo "NU: rezultatul difera de cel asteptat — NU face commit; spune-i lui Claude."
  echo "--- asteptat:"; echo "$asteptat"; echo "--- obtinut:"; echo "$efectiv"
  echo "(inapoi la starea de dinainte: cd $r && git reset -q --hard HEAD)"; exit 1
fi
echo "ok   4. git diff --cached --raw identic cu cel asteptat:"
echo "$efectiv" | sed 's/^/       /'
echo ""
echo "Gata de commit: cd $r && git commit -m \"...\" (mesajul e in discutie)"
