#!/bin/sh
# verifica-site.sh — verificarea unica a intregului site norgedan.  Versiunea 3.
#
# Inlocuieste scripts/verifica.sh (corpus) si scripts/verifica-hub.sh (hub).
# Sursa de adevar: scripts/documente.tsv — un rand = un document = o pereche RO+NO.
#
# Utilizare (din orice director):
#   sh ~/norgedan.github.io/scripts/verifica-site.sh            verificare completa
#   sh ~/norgedan.github.io/scripts/verifica-site.sh --tablou   doar tabloul
#   ... --github          ca mai sus + pagina GitHub a fiecarui repo (retea)
#   ... --ci              in GitHub Actions: tot, fara ce tine de clona locala
#   ... --doar NN [NN...] doar sectiunile NN, ca la --ci, si cele de care au nevoie (pas238, C72);
#                         verificare PARTIALA: nu inlocuieste garda intreaga, iar push-ul n-o foloseste
#   ... --doar-proba      fiecare --doar N comparat cu [N] din garda intreaga (cateva minute)
#   ... --push <repo>     folosit de hook-ul pre-push (aduce starea de pe GitHub)
#   ... --amprente        dupa ce o afirmatie a fost (re)verificata la sursa:
#                         rescrie scripts/amprente.tsv din paginile de acum
#   ... --capitole        dupa ce un capitol a fost (re)verificat la sursa (pas63):
#                         rescrie titlul si amprentele in scripts/capitole-verificate.tsv
#   ... --surse           ca verificarea manuala + citatele exacte din surse.tsv confruntate
#                         cu pagina lor, prin retea (pas68)
#   ... --mostra [N] [--citat]   N dovezi citite doar de Claude, pentru ochiul omului (pas134)
#   ... --confirma <id> <url>    omul a citit sursa si o sustine: randul lui in surse.tsv
#
# Cod de iesire: 0 = curat, 1 = probleme, 2 = utilizare gresita.
#
# Portabil POSIX — BSD si GNU.  Fara \n in sed, fara \| in grep, fara sed -i,
# fara conducte care pierd contorul, fara intervale sed.
#
# Principii:
#  - HTML-ul se citeste ca tag-uri reale (awk, RS=">"), nu cu grep pe text:
#    un exemplu scris in <pre> nu mai poate pacali verificarea.
#  - Toate clonele sunt surori:  RADACINA/norgedan.github.io, RADACINA/corpus ...
#  - OK se afiseaza o data pe sectiune; problemele, fiecare in parte.

BASE="https://norgedan.github.io"
OG_IMG="$BASE/og.png"     # pas82: imaginea de distribuire a tuturor documentelor

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd) || exit 1
# pas136: functiile comune ale programelor awk — o singura copie, in scripts/lib.awk
LIB_AWK=$(cat "$SCRIPT_DIR/lib.awk" 2>/dev/null)
[ -n "$LIB_AWK" ] || { echo "PROBLEMA scripts/lib.awk lipseste sau e gol — garda nu poate rula fara functiile comune" >&2; exit 1; }
# pas197: cititorul comun al marcajelor de afirmatie ([13]); fara el, garda nu porneste
[ -s "$SCRIPT_DIR/marcaje.awk" ] || { echo "PROBLEMA lipseste scripts/marcaje.awk (cititorul marcajelor) — garda nu poate rula fara el" >&2; exit 1; }
# pas211: textul capitolelor ([18], [19]) si definitia riscului ([19]) — comune cu lentilele
[ -s "$SCRIPT_DIR/textcap.awk" ] || { echo "PROBLEMA lipseste scripts/textcap.awk (textul capitolelor) — garda nu poate rula fara el" >&2; exit 1; }
[ -s "$SCRIPT_DIR/risc.awk" ] || { echo "PROBLEMA lipseste scripts/risc.awk (riscul capitolelor) — garda nu poate rula fara el" >&2; exit 1; }
# pas181: tiparele pentru text ascuns si fraze adresate masinilor ([22], --surse) — comune cu aplica.sh
[ -s "$SCRIPT_DIR/injectii.sh" ] || { echo "PROBLEMA scripts/injectii.sh lipseste sau e gol — garda nu poate cauta textul ascuns" >&2; exit 1; }
. "$SCRIPT_DIR/injectii.sh"
HUB=$(dirname "$SCRIPT_DIR")
HUBNAME=$(basename "$HUB")
RADACINA=$(dirname "$HUB")
MANIFEST="$SCRIPT_DIR/documente.tsv"
ABOUT="$SCRIPT_DIR/about.tsv"
RETRASE="$SCRIPT_DIR/retrase.txt"
AFIRMATII="$SCRIPT_DIR/afirmatii.tsv"
AMPRENTE="$SCRIPT_DIR/amprente.tsv"
CERT="$SCRIPT_DIR/certitudini.txt"
CERT_OK="$SCRIPT_DIR/certitudini-ok.txt"
TAB=$(printf '\t')

MOD=manual
PUSH_REPO=""; DOAR=""
case "${1:-}" in
  "")        ;;
  --tablou)  MOD=tablou ;;
  --amprente) MOD=amprente ;;
  --capitole) MOD=capitole ;;
  --surse)   MOD=surse ;;
  --github)  MOD=github ;;
  --ci)      MOD=ci ;;
  --push)    MOD=push; PUSH_REPO="${2:-}" ;;
  --doar-proba) MOD=doarproba ;;
  --doar)    MOD=ci; shift; DOAR="$*"
             if [ "$DOAR" = surse ]; then MOD=surse; DOAR=0; fi   # pas266 (P9): doar partea --surse
             case "$DOAR" in ''|*[!0-9\ ]*) echo "utilizare: sh $0 --doar NN [NN...]   (numerele sectiunilor, de ex. 13 22)" >&2; exit 2 ;; esac ;;
  --cauta)   MOD=cauta; CAUTA="${2:-}" ;;
  --cifre)   MOD=cifre; CIFRE_DOC="${2:-}" ;;
  --curatenie) MOD=curatenie ;;
  --mostra|--confirma) MOD=mostra ;;
  --reguli)  MOD=reguli ;;
  *)         echo "utilizare: sh $0 [--tablou | --github | --ci | --doar NN... | --doar-proba | --push <repo> | --amprente | --capitole | --surse | --cauta <text> | --cifre <document> | --curatenie | --mostra [N] [--citat] | --confirma <id> <url> | --reguli]" >&2; exit 2 ;;
esac
# pas139: --reguli — dupa o schimbare VOITA a unei reguli sau a bibliotecii: rescrie amprentele
# din scripts/reguli/reguli.tsv.  (Martorul din jurnal, amprenta registrului insusi, scos in
# pas227, B13: il acopera intreg sigiliul lui Bogdan, care pazeste si scripts/reguli/.)
if [ "$MOD" = reguli ]; then
  R="$SCRIPT_DIR/reguli/reguli.tsv"
  [ -f "$R" ] || { echo "PROBLEMA scripts/reguli/reguli.tsv lipseste" >&2; exit 1; }
  sha1f() { if command -v sha256 >/dev/null 2>&1; then sha256 -q "$1"; else sha256sum "$1" | cut -d' ' -f1; fi; }
  T=$(mktemp /tmp/verifica-site.XXXXXX) || exit 1
  while IFS= read -r l; do
    case $l in '#'*|'') printf '%s\n' "$l"; continue ;; esac
    f=$(printf '%s\n' "$l" | cut -f2)
    [ -s "$SCRIPT_DIR/$f" ] || { echo "PROBLEMA scripts/$f lipseste sau e gol — nimic scris" >&2; rm -f "$T"; exit 1; }
    printf '%s\t%s\n' "$(printf '%s\n' "$l" | cut -f1-3)" "$(sha1f "$SCRIPT_DIR/$f")"
  done < "$R" > "$T"
  if cmp -s "$T" "$R"; then echo "  reguli.tsv: amprentele erau deja la zi"; rm -f "$T"
  else diff "$R" "$T" | grep '^>' | cut -f2,4 | sed 's/^/  amprenta noua: /'; cp "$T" "$R" && rm -f "$T"; fi
  echo "  Urmeaza: garda, commit in hub (scripts/reguli/reguli.tsv), apoi sigiliul (pazitor.sh --sigileaza)."
  exit 0
fi
# pas134: ochi de om pe dovezi (gravitatea 2) — mostra.sh alege, arata si scrie confirmarea
if [ "$MOD" = mostra ]; then
  [ -f "$SCRIPT_DIR/mostra.sh" ] || { echo "PROBLEMA scripts/mostra.sh lipseste" >&2; exit 1; }
  exec sh "$SCRIPT_DIR/mostra.sh" "$@"
fi
# pas238 (C72): proba lui --doar — o sectiune rulata singura spune exact ce spune in garda intreaga
if [ "$MOD" = doarproba ]; then
  P=$(mktemp -d /tmp/verifica-site.XXXXXX) || exit 1
  trap 'rm -rf "$P"' EXIT; trap 'exit 1' INT TERM HUP
  NORGEDAN_API_DIR=/nu-exista; export NORGEDAN_API_DIR   # [12] fara retea, la fel in ambele rulari
  bloc() { awk -v N="[$1]" '/^\[[0-9]+\] / { p = ($1 == N) } /^  TABLOUL|^  REZULTAT|^====/ { p = 0 } p && NF' "$2"; }
  DP_SH=${VSH:-sh}; n=0; rau=0
  $DP_SH "$0" --ci < /dev/null > "$P/plin" 2>&1
  for d_n in $(awk '/^(titlu|regula) [0-9]/ { print $2 }' "$0"); do
    n=$((n + 1)); $DP_SH "$0" --doar "$d_n" < /dev/null > "$P/doar" 2>&1
    bloc "$d_n" "$P/plin" > "$P/a"; bloc "$d_n" "$P/doar" > "$P/b"
    if [ -s "$P/a" ] && cmp -s "$P/a" "$P/b" && grep -q 'REZULTAT PARTIAL' "$P/doar"; then echo "  ok      [$d_n]"
    else echo "  GRESIT  [$d_n]: singura spune altceva decat in garda intreaga (nevoie_de?)"; rau=$((rau + 1)); fi
  done
  [ "$n" -ge 20 ] || { echo "PROBA: doar $n sectiuni gasite — proba nu e intreaga"; exit 1; }
  [ "$rau" -eq 0 ] && { echo "PROBA: toate cele $n sectiuni, la fel singure si in garda intreaga"; exit 0; }
  echo "PROBA: $rau din $n sectiuni difera"; exit 1
fi
# pas132: rutina de curatenie (regula 11) — doar listeaza; sterge doar Bogdan
if [ "$MOD" = curatenie ]; then
  [ -f "$SCRIPT_DIR/curatenie.sh" ] || { echo "PROBLEMA scripts/curatenie.sh lipseste" >&2; exit 1; }
  RADACINA="$RADACINA" exec sh "$SCRIPT_DIR/curatenie.sh"
fi

# Locale pentru numararea cuvintelor: wc -w numara diferit pe text cu
# diacritice in POSIX fata de UTF-8.  Primul locale UTF-8 disponibil.
LOCALE_NUM=C
for L in C.UTF-8 en_US.UTF-8 ro_RO.UTF-8; do
  if echo "a" | LC_ALL="$L" wc -w >/dev/null 2>&1; then LOCALE_NUM="$L"; break; fi
done

W=$(mktemp -d /tmp/verifica-site.XXXXXX) || exit 1
trap 'rm -rf "$W"' EXIT
trap 'exit 1' INT TERM HUP
mkdir "$W/t"
: > "$W/prob"; : > "$W/aten"

# La push, git da hook-ului pe stdin ce pleaca:  ref-local sha-local ref-distant sha-distant.
# Se citeste aici, la inceput, inainte ca vreo comanda sa poata consuma stdin-ul (pas55).
: > "$W/pushin"
if [ "$MOD" = push ] && [ ! -t 0 ]; then cat > "$W/pushin"; fi

ok()       { echo "  OK       $1"; }
problema() { echo "  PROBLEMA $1"; echo x >> "$W/prob"; }
atentie()  { echo "  ATENTIE  $1"; echo x >> "$W/aten"; }
titlu()    { echo ""; echo "[$1] $2"; }

# regula <numar> (pas138) — dirijorul unei reguli mutate in scripts/reguli/: titlul din
# registru, fisierul rulat cu directorul registrelor si cel al pregatirii, rezultatele
# numarate.  Un fisier lipsa, gol sau oprit inainte de capat e PROBLEMA, nu tacere.
# pas139: registrul tine si amprenta sha256 a fiecarui fisier; un fisier schimbat fara
# ca amprenta lui sa fie inregistrata (--reguli) NU se ruleaza.
REGULI="$SCRIPT_DIR/reguli/reguli.tsv"
sha_fis() { if command -v sha256 >/dev/null 2>&1; then sha256 -q "$1"; else sha256sum "$1" | cut -d' ' -f1; fi; }
regula() {
  rg_l=$(grep "^$1$TAB" "$REGULI" 2>/dev/null | head -n 1)
  rg_f=$(printf '%s\n' "$rg_l" | cut -f2); rg_t=$(printf '%s\n' "$rg_l" | cut -f3); rg_a=$(printf '%s\n' "$rg_l" | cut -f4)
  titlu "$1" "${rg_t:-(regula fara titlu)}"
  if [ -z "$rg_l" ]; then problema "regula [$1] nu e in scripts/reguli/reguli.tsv"; return; fi
  if [ ! -s "$SCRIPT_DIR/$rg_f" ]; then problema "regula [$1]: scripts/$rg_f lipseste sau e gol"; return; fi
  if [ "$(sha_fis "$SCRIPT_DIR/$rg_f")" != "$rg_a" ]; then problema "regula [$1]: scripts/$rg_f s-a schimbat fara sa fie inregistrat in reguli.tsv — nu o rulez (schimbare voita: sh scripts/verifica-site.sh --reguli)"; return; fi
  sh "$SCRIPT_DIR/$rg_f" "$SCRIPT_DIR" "$W" > "$W/rg.out" 2> "$W/rg.err"; rg_c=$?
  cat "$W/rg.out"
  grep '^  PROBLEMA ' "$W/rg.out" | sed 's/.*/x/' >> "$W/prob"
  grep '^  ATENTIE  ' "$W/rg.out" | sed 's/.*/x/' >> "$W/aten"
  if [ "$rg_c" -ne 0 ]; then problema "regula [$1] n-a rulat pana la capat (scripts/$rg_f, iesire $rg_c): $(head -n 1 "$W/rg.err")"
  elif ! grep -Eq '^  (OK|PROBLEMA|ATENTIE) ' "$W/rg.out"; then problema "regula [$1] n-a spus nimic (scripts/$rg_f) — o regula care tace nu a verificat"; fi
}

# ════════════════════════════════════════════════════════════════════
# Uneltele de lucru (pas96) — nu verifica nimic, doar arata; ies inainte de verificare
# ════════════════════════════════════════════════════════════════════
# --cauta <text>   unde apare un text: in registre (afirmatii, surse, erori, capitole,
#                  acceptari, retrase) si in paginile celor 6 repo-uri, cu contextul.
#                  Inainte de a declara o cifra „fara sursa” sau de a schimba un fapt
#                  intr-un document: ce stim deja despre el, si unde altundeva apare.
#                  Literele mari/mici nu conteaza (doar la literele fara diacritice).
#                  pas99: cuvinte intregi — „Le Pen” nu mai gaseste „ele pentru”; o
#                  litera cu diacritice e litera, nu granita.  Cu * la sfarsit, prefix:
#                  „Austri*” gaseste si „Austriei”.
# --cifre <id>     pentru un document din documente.tsv: capitol cu capitol, cifrele care
#                  apar doar in RO sau doar in NO (fara trimiterile biblice si anii
#                  editiilor 1688/1930).  O cifra doar in RO e adesea un pasaj netradus.
# text_simplu: o pagina HTML ca text, fara <script>, <style>, comentarii si tag-uri
# cauta_awk (pas99): gasit(ls, lt, de) = prima pozitie >= de unde lt apare in ls ca text
# intreg (0 = nicaieri).  Litera = A-Z a-z 0-9 sau orice octet UTF-8 (>= \200: diacriticele,
# chirilica).  Granita se cere doar unde T insusi incepe / se termina cu o litera;
# P=1 (steluta la sfarsit) = prefix, fara granita la dreapta.
cauta_awk='function lit(c) { return c ~ /[A-Za-z0-9]/ || c >= "\200" }
function gasit(ls, lt, de,   i, k, p, u) { k = de
    while ((i = index(substr(ls, k), lt)) > 0) { p = k + i - 1; u = p + length(lt)
      if ((!lit(substr(lt, 1, 1)) || p == 1 || !lit(substr(ls, p - 1, 1))) &&
          (P || !lit(substr(lt, length(lt), 1)) || !lit(substr(ls, u, 1)))) return p
      k = p + 1 }
    return 0 }'
text_simplu() { LC_ALL=C awk 'BEGIN { RS = "\001" } { s = $0
    while ((i = index(s, "<!--")) > 0) { j = index(substr(s, i), "-->"); if (j == 0) { s = substr(s, 1, i - 1); break } s = substr(s, 1, i - 1) " " substr(s, i + j + 2) }
    for (q = 1; q <= 2; q++) { tg = (q == 1) ? "script" : "style"
      while ((i = index(s, "<" tg)) > 0) { j = index(substr(s, i), "</" tg ">"); if (j == 0) { s = substr(s, 1, i - 1); break } s = substr(s, 1, i - 1) " " substr(s, i + j + length(tg) + 2) } }
    gsub(/<[^>]*>/, " ", s); gsub(/&nbsp;/, " ", s); gsub(/\302\240/, " ", s); gsub(/[ \t\r\n]+/, " ", s); print s }' "$1"; }
if [ "$MOD" = cauta ]; then
  [ -n "$CAUTA" ] || { echo "utilizare: sh $0 --cauta <text>" >&2; exit 2; }
  PREF=0; case $CAUTA in *'*') PREF=1; CAUTA=${CAUTA%'*'} ;; esac
  [ -n "$CAUTA" ] || { echo "utilizare: sh $0 --cauta <text>" >&2; exit 2; }
  echo ""; echo "  --cauta: „$CAUTA”$( [ "$PREF" = 1 ] && echo ' (prefix)')"; echo ""
  echo "  In registre:"
  gr=0
  for f in afirmatii.tsv surse.tsv erori.tsv capitole-verificate.tsv cifre-ok.txt certitudini-ok.txt paritate-ok.txt retrase.txt surse-datorie.txt; do
    [ -f "$SCRIPT_DIR/$f" ] || continue
    LC_ALL=C awk -v T="$CAUTA" -v P="$PREF" "$cauta_awk"'
      /^#/ { next } gasit(tolower($0), tolower(T), 1) { print NR ":" $0 }' "$SCRIPT_DIR/$f" | while IFS= read -r l; do
      printf '    %s:%s\n' "$f" "$(printf '%s' "$l" | tr '\t' ' ' | cut -c1-220)"; done
  done > "$W/c_reg"
  if [ -s "$W/c_reg" ]; then cat "$W/c_reg"; else echo "    nimic"; fi
  echo ""; echo "  In pagini:"
  for r in norgedan.github.io corpus corpus2 opera limba limba-ro-final; do
    [ -d "$RADACINA/$r" ] || continue
    find "$RADACINA/$r" -name .git -prune -o -type f -name '*.html' -print
  done | LC_ALL=C sort > "$W/c_html"
  while IFS= read -r f; do
    text_simplu "$f" | LC_ALL=C awk -v T="$CAUTA" -v P="$PREF" -v R="${f#"$RADACINA"/}" "$cauta_awk"'
      { s = $0; ls = tolower(s); lt = tolower(T); n = 0; k = 1
        while ((i = gasit(ls, lt, k)) > 0 && n < 5) { n++
          a = i - 80; if (a < 1) a = 1; f = substr(s, a, 160 + length(T))
          sub(/^[^ ]* /, "", f); sub(/ [^ ]*$/, "", f)
          printf "    %s:  … %s …\n", R, f
          k = i + length(T) }
        if (gasit(ls, lt, k) > 0) printf "    %s:  (si alte aparitii)\n", R }'
  done < "$W/c_html" > "$W/c_pag"
  if [ -s "$W/c_pag" ]; then cat "$W/c_pag"; else echo "    nimic"; fi
  echo ""
  echo "  $(wc -l < "$W/c_reg" | tr -d ' ') randuri in registre; $(cut -d: -f1 "$W/c_pag" | sort -u | grep -c .) pagini"
  echo ""
  exit 0
fi
if [ "$MOD" = cifre ]; then
  [ -n "$CIFRE_DOC" ] || { echo "utilizare: sh $0 --cifre <document> (de ex. corpus-06)" >&2; exit 2; }
  rand=$(grep -v '^#' "$MANIFEST" | awk -F'\t' -v d="$CIFRE_DOC" '$1 == d')
  [ -n "$rand" ] || { echo "  --cifre: „$CIFRE_DOC” nu e in documente.tsv" >&2; exit 2; }
  repo=$(printf '%s' "$rand" | cut -f3); ro=$(printf '%s' "$rand" | cut -f4); no=$(printf '%s' "$rand" | cut -f5)
  for p in "ro $RADACINA/$repo/$ro" "no $RADACINA/$repo/$no"; do
    LC_ALL=C awk -v L="${p%% *}" "$LIB_AWK"'BEGIN { RS = "\001" }
      { s = $0
        while ((i = index(s, "<!--")) > 0) { j = index(substr(s, i), "-->"); if (j == 0) { s = substr(s, 1, i - 1); break } s = substr(s, 1, i - 1) " " substr(s, i + j + 2) }
        gsub(/<cite[^>]*>[^<]*<\/cite>/, " ", s); gsub(/<style[^>]*>[^<]*<\/style>/, " ", s)
        n = split(s, cap, "<h2")
        for (k = 2; k <= n; k++) { t = cap[k]
          tit = t; sub(/<\/h2>.*/, "", tit); sub(/^[^>]*>/, "", tit); gsub(/<[^>]*>/, "", tit)
          gsub(/<[^>]*>/, " ", t); gsub(/&nbsp;/, " ", t); t = normcifre(t)
          gsub(/[0-9]+:[0-9]+([-–][0-9]+)?/, " ", t)
          while (match(t, /[0-9]+([.,][0-9]+)?/)) { m = substr(t, RSTART, RLENGTH); gsub(/,/, ".", m)
            if (m != "1688" && m != "1930") print L "\t" (k - 1) "\t" m "\t" tit
            t = substr(t, RSTART + RLENGTH) } } }' "${p#* }"
  done > "$W/cifre_all"
  echo ""; echo "  --cifre $CIFRE_DOC: cifrele care apar doar intr-o limba, capitol cu capitol (poz = al catelea <h2>)"; echo ""
  awk -F'\t' '
    { k = $2; v[$1, k, $3] = 1; if ($1 == "ro") tr[k] = $4; cap[k] = 1 }
    END { for (k = 1; k <= 400; k++) if (k in cap) { dr = ""; dn = ""
            for (q in v) { split(q, y, SUBSEP); if (y[2] != k) continue
              if (y[1] == "ro" && !(("no", k, y[3]) in v)) dr = dr " " y[3]
              if (y[1] == "no" && !(("ro", k, y[3]) in v)) dn = dn " " y[3] }
            if (dr != "" || dn != "") { n++; printf "  poz %d  %s\n      doar RO:%s\n      doar NO:%s\n", k, substr(tr[k], 1, 60), (dr == "" ? " -" : dr), (dn == "" ? " -" : dn) } }
          if (n == 0) print "  aceleasi cifre in RO si NO, in fiecare capitol" }' "$W/cifre_all"
  echo ""
  echo "  O cifra doar in RO poate fi un pasaj netradus; doar in NO, o adaptare (ex. „Norsk perspektiv”)"
  echo "  sau o cifra scrisa in litere in RO.  Daca NO are alt numar de capitole, pozitiile nu corespund."
  echo ""
  exit 0
fi

# ════════════════════════════════════════════════════════════════════
# Uneltele awk — scrise o data, folosite peste tot
# ════════════════════════════════════════════════════════════════════

# tags.awk: scoate tag-urile reale dintr-un fisier HTML.
# Iesire, cate o linie pe tag:   nume TAB atr TAB val TAB atr TAB val ...
# si pentru <title>:             TITLE TAB text
# Sare peste comentarii si peste continutul <style> / <script>.
cat > "$W/tags.awk" <<'AWK'
BEGIN { RS = ">"; incom = 0; raw = ""; intitle = 0 }
{
  r = $0
  gsub(/[\r\n\t]/, " ", r)
  if (incom) { if (r ~ /--$/) incom = 0; next }
  if (raw != "") {
    k = index(r, "</" raw)
    if (k > 0) raw = ""
    next
  }
  i = index(r, "<")
  if (i == 0) next
  text = substr(r, 1, i - 1)
  t = substr(r, i + 1)
  if (substr(t, 1, 3) == "!--") { if (t !~ /--$/) incom = 1; next }
  if (t ~ /^\//) {
    if (intitle && tolower(substr(t, 2, 5)) == "title") {
      sub(/^ +/, "", text); sub(/ +$/, "", text)
      print "TITLE\t" text
      intitle = 0
    }
    next
  }
  if (t !~ /^[a-zA-Z]/) next
  match(t, /^[a-zA-Z0-9]+/)
  name = tolower(substr(t, 1, RLENGTH))
  t = substr(t, RLENGTH + 1)
  line = name; rau = 0
  while (match(t, /[a-zA-Z_:][-a-zA-Z0-9_:.]* *= *"[^"]*"/)) {
    # pas90: ce sta intre atributele citite nu are voie sa contina "=": acolo ar fi un
    # atribut cu ghilimele simple sau fara ghilimele, pe care nicio verificare nu l-ar vedea
    if (substr(t, 1, RSTART - 1) ~ /=/) rau = 1
    a = substr(t, RSTART, RLENGTH)
    t = substr(t, RSTART + RLENGTH)
    k = a; sub(/ *=.*/, "", k)
    v = a; sub(/^[^"]*"/, "", v); sub(/"$/, "", v)
    line = line "\t" tolower(k) "\t" v
  }
  if (t ~ /=/) rau = 1
  print line
  if (rau) print "!ATR\t" name
  if (name == "style" || name == "script") raw = name
  if (name == "title") intitle = 1
}
AWK

# attr.awk: dintr-un fisier de tag-uri, valorile atributului W ale
# tag-urilor T care au atributul K egal cu V  (K gol = orice tag T).
cat > "$W/attr.awk" <<'AWK'
BEGIN { FS = "\t" }
$1 == T {
  split("", a)
  for (i = 2; i < NF; i += 2) a[$i] = $(i + 1)
  if (K == "" || ((K in a) && a[K] == V)) if (Wn in a) print a[Wn]
}
AWK

# links.awk: toate trimiterile interne ale unei pagini, rezolvate.
# Intrare: fisierul de tag-uri.  Variabile: P (calea URL a paginii),
# BASE, RAD, HUB, REPOS (repo-urile, fara hub, separate prin spatiu).
# Iesire: fisier-tinta TAB ancora TAB href-original TAB cale-URL
cat > "$W/links.awk" <<'AWK'
function norm(p,   n, a, s, i, k, out) {
  n = split(p, a, "/"); k = 0; split("", s)
  for (i = 1; i <= n; i++) {
    if (a[i] == "" || a[i] == ".") continue
    if (a[i] == "..") { if (k > 0) k--; continue }
    s[++k] = a[i]
  }
  out = ""
  for (i = 1; i <= k; i++) out = out "/" s[i]
  if (out == "" || p ~ /\/$/ || a[n] == "." || a[n] == "..") out = out "/"
  return out
}
function tofile(p,   seg, rest, k, f) {
  seg = substr(p, 2); rest = ""
  k = index(seg, "/")
  if (k > 0) { rest = substr(seg, k + 1); seg = substr(seg, 1, k - 1) }
  if (seg in isrepo) f = RAD "/" seg "/" rest
  else f = HUB p
  if (f ~ /\/$/) f = f "index.html"
  return f
}
BEGIN {
  FS = "\t"
  n = split(REPOS, rr, " ")
  for (i = 1; i <= n; i++) isrepo[rr[i]] = 1
  dir = P; sub(/[^\/]*$/, "", dir)
}
$1 == "a" || $1 == "link" || $1 == "img" || $1 == "script" || $1 == "source" || $1 == "iframe" {
  for (i = 2; i < NF; i += 2) {
    if ($i != "href" && $i != "src") continue
    h = $(i + 1); orig = h
    frag = ""
    k = index(h, "#"); if (k > 0) { frag = substr(h, k + 1); h = substr(h, 1, k - 1) }
    k = index(h, "?"); if (k > 0) h = substr(h, 1, k - 1)
    if (index(h, BASE) == 1) { h = substr(h, length(BASE) + 1); if (h == "") h = "/" }
    else if (h ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ || h ~ /^\/\//) continue
    if (h == "") p = P
    else if (h ~ /^\//) p = h
    else p = dir h
    p = norm(p)
    if (frag == "") frag = "-"      # camp gol: read cu IFS=TAB ar contopi tab-urile
    print tofile(p) "\t" frag "\t" orig "\t" p
  }
}
AWK

# fisier -> numele fisierului sau de tag-uri
tagsf() { echo "$W/t/$(echo "$1" | sed 's|/|_|g')"; }

# valoare de atribut:  val <fisier> <tag> <atr-cheie> <valoare-cheie> <atr-dorit>
val() { awk -v T="$2" -v K="$3" -v V="$4" -v Wn="$5" -f "$W/attr.awk" "$(tagsf "$1")"; }

# URL canonic pentru <repo> <cale>
url_of() {
  case "$2" in
    index.html)   p="" ;;
    */index.html) p="${2%index.html}" ;;
    *)            p="$2" ;;
  esac
  if [ "$1" = "$HUBNAME" ]; then echo "$BASE/$p"; else echo "$BASE/$1/$p"; fi
}

# cuvinte intr-un fisier: textul, fara CSS si fara cod JavaScript (<script>).
# Pana la 18 oct 2026 codul butonului „Asculta” se numara si el (275 de cuvinte).
cuvinte() {
  awk '/<style>/{s=1} /<\/style>/{s=0;next} /<script/{c=1} /<\/script>/{c=0;next} !s && !c' "$1" \
    | sed -e 's/<a class="nd-dov"[^>]*>[^<]*<\/a>//g' -e 's/<[^>]*>//g' | LC_ALL="$LOCALE_NUM" wc -w | tr -d ' '
}

# textul unei pagini pentru cautari (pas55): fara CSS si cod, fara tag-uri, cu
# &nbsp; si spatiul neseparabil (U+00A0) ca spatiu, totul pe un rand, spatiile unificate.
# O formulare sau o cifra rupta de un tag (<em>), de &nbsp; sau de un rand nou
# nu mai scapa nevazuta.  Octet cu octet (LC_ALL=C), identic pe BSD si GNU.
NBSP=$(printf '\302\240')
# pas90: cratima discreta (U+00AD) e invizibila in pagina; in mijlocul unui cuvant
# („demon­strat”) l-ar ascunde de cautari.  Se scoate din textul cautat.
SHY=$(printf '\302\255')
text_normalizat() {
  awk '/<style>/{s=1} /<\/style>/{s=0;next} /<script/{c=1} /<\/script>/{c=0;next} !s && !c' "$1" \
    | tr '\n\r\t' '   ' | LC_ALL=C sed -e 's/<a class="nd-dov"[^>]*>[^<]*<\/a>//g' -e 's/<[^>]*>/ /g' -e 's/&nbsp;/ /g' -e "s/$NBSP/ /g" -e "s/$SHY//g" | tr -s ' '
}

# pagina interna = marcata noindex
e_intern() {
  awk -v T=meta -v K=name -v V=robots -v Wn=content -f "$W/attr.awk" "$(tagsf "$1")" \
    | grep -q noindex
}

echo ""
echo "===================================================="
echo "  verifica-site.sh  ·  v3  ·  mod: $MOD${DOAR:+ · DOAR sectiunile $DOAR}"
echo "  radacina clonelor: $RADACINA"
echo "===================================================="

# ════════════════════════════════════════════════════════════════════
titlu 1 "Manifestul documente.tsv"
# ════════════════════════════════════════════════════════════════════

if [ ! -f "$MANIFEST" ]; then
  problema "lipseste $MANIFEST — fara manifest nu exista tablou"
  echo ""; echo "  REZULTAT: manifest absent. NU face push."; exit 1
fi

grep -v '^#' "$MANIFEST" | grep -v '^[[:space:]]*$' > "$W/m"

awk -F'\t' '
  NF != 7 { print "rand " NR ": " NF " coloane, trebuie 7"; next }
  {
    for (i = 1; i <= 7; i++) if ($i == "") print "rand " NR ": coloana " i " e goala"
    if (id[$1]++)            print "id duplicat: " $1
    if (f[$3 "/" $4]++)      print "fisier folosit de doua ori: " $3 "/" $4
    if (f[$3 "/" $5]++)      print "fisier folosit de doua ori: " $3 "/" $5
  }' "$W/m" > "$W/merr"

if [ -s "$W/merr" ]; then
  while read -r l; do problema "manifest: $l"; done < "$W/merr"
else
  ok "$(wc -l < "$W/m" | tr -d ' ') documente, structura corecta"
fi

# repo-urile, in ordinea din manifest; hub-ul e mereu inclus
{ echo "$HUBNAME"; cut -f3 "$W/m"; } | awk '!s[$0]++' > "$W/repos"
REPOS_FARA_HUB=$(grep -vx "$HUBNAME" "$W/repos" | tr '\n' ' ')

# lista plata a fisierelor-document:  repo TAB cale TAB limba TAB id TAB colectie TAB titlu
awk -F'\t' 'BEGIN{OFS="\t"} {print $3,$4,"ro",$1,$2,$6; print $3,$5,"no",$1,$2,$7}' "$W/m" > "$W/docs"

# ════════════════════════════════════════════════════════════════════
# Tabloul (si modul --tablou)
# ════════════════════════════════════════════════════════════════════

: > "$W/cuv"
while IFS="$TAB" read -r repo cale limba id col tit; do
  f="$RADACINA/$repo/$cale"
  n=0; [ -f "$f" ] && n=$(cuvinte "$f")
  printf '%s\t%s\t%s\t%s\n' "$col" "$limba" "$n" "$id" >> "$W/cuv"
done < "$W/docs"

tablou() {
  echo ""
  echo "  TABLOUL SITE-ULUI  (document = pereche RO+NO)"
  echo "  ----------------------------------------------------------------"
  awk -F'\t' '
    { if (!($1 in n)) ord[++k] = $1
      if ($2 == "ro") { n[$1]++; ro[$1] += $3 } else no[$1] += $3 }
    END {
      printf "  %-16s %10s %10s %10s %10s\n", "colectie", "documente", "cuv. RO", "cuv. NO", "total"
      for (i = 1; i <= k; i++) {
        c = ord[i]; t = ro[c] + no[c]
        printf "  %-16s %10d %10d %10d %10d\n", c, n[c], ro[c], no[c], t
        N += n[c]; R += ro[c]; O += no[c]
      }
      printf "  %-16s %10d %10d %10d %10d\n", "TOTAL", N, R, O, R + O
    }' "$W/cuv"
  echo "  ----------------------------------------------------------------"
  echo "  numarat fara CSS, cod si tag-uri, locale $LOCALE_NUM"
  if [ -f "$AFIRMATII" ]; then
    grep -v '^#' "$AFIRMATII" | grep -v '^[[:space:]]*$' | awk -F'\t' '
      { n++; s[$3]++ }
      END { printf "  afirmatii in registru: %d  (verificate %d, de verificat %d, de corectat %d)\n", n, s["verificat"], s["de-verificat"], s["de-corectat"] }'
  fi
}

TOTAL_CUV=$(awk -F'\t' '{s += $3} END {print s + 0}' "$W/cuv")

if [ "$MOD" = "tablou" ]; then tablou; echo ""; exit 0; fi

# ── --doar NN (pas238, C72) ──────────────────────────────────────────────
# Sectiunea nu are o a doua copie: textul ei se taie chiar din acest fisier (de la randul „titlu N”
# sau „regula N” pana la urmatorul) si se ruleaza aici, dupa [1].  [2] intra mereu: ea citeste
# paginile pentru celelalte.  nevoie_de spune ce alta sectiune lasa in urma ceva cerut de N;
# --doar-proba compara fiecare --doar N cu randurile lui [N] din garda intreaga.
# Partial se spune partial: niciodata „Poti face push”.
nevoie_de() { case "$1" in 0) echo 22 ;; 5) echo 4 ;; 19|21) echo 18 ;; 20) echo 13 ;; 26) echo 18 ;; esac; }
# pas266: 0 = partea --surse (blocul lui MOD=surse), cu [22] inainte: de acolo vin tiparele
sectiune() { [ "$1" = 0 ] && { awk '/^if \[ "\$MOD" = surse \]; then$/ { p = 1 } p; p && /^fi$/ { exit }' "$SCRIPT_DIR/verifica-site.sh"; return; }
             awk -v N="$1" '/^(titlu|regula) [0-9]/ { p = ($2 == N) } /^tablou$/ { p = 0 } p' "$SCRIPT_DIR/verifica-site.sh"; }
if [ -n "$DOAR" ]; then
  for d_n in $DOAR; do   # intai numele, ca sa nu se verifice pe jumatate
    [ -n "$(sectiune "$d_n")" ] || { echo "  NU: sectiunea [$d_n] nu exista in garda — nimic nu s-a verificat" >&2; exit 2; }
  done
  echo 2 > "$W/doar"
  for d_n in $DOAR; do for d_x in $(nevoie_de "$d_n") "$d_n"; do echo "$d_x" >> "$W/doar"; done; done
  SURSE="$SCRIPT_DIR/surse.tsv"
  for d_n in $(sort -n -u "$W/doar" | awk '$1 == 0 { z = 1; next } { print } END { if (z) print 0 }'); do
    [ "$d_n" = 1 ] && continue
    sectiune "$d_n" > "$W/doar.sh"
    eval "$(cat "$W/doar.sh")"
  done
  echo ""
  probleme=$(wc -l < "$W/prob" | tr -d ' '); atentii=$(wc -l < "$W/aten" | tr -d ' ')
  echo "  REZULTAT PARTIAL (doar [$(echo "$DOAR" | sed 's/  */], [/g')] si ce le trebuie): $probleme probleme, $atentii atentionari. NU inlocuieste garda intreaga."
  echo ""
  [ "$probleme" -eq 0 ]; exit
fi

# ════════════════════════════════════════════════════════════════════
titlu 2 "Inventar: fiecare pagina de pe disc e cunoscuta"
# ════════════════════════════════════════════════════════════════════
# Orice .html e fie document din manifest, fie pagina de structura
# (index.html, 404.html, verificarea Google, teme.html in hub), fie pagina interna (noindex).
# Altceva = fisier pe care tabloul nu-l cunoaste.

: > "$W/html"
while read -r repo; do
  d="$RADACINA/$repo"
  if [ ! -d "$d" ]; then problema "clona $repo lipseste din $RADACINA"; continue; fi
  find "$d" -name .git -prune -o -type f -name '*.html' -print | sort >> "$W/html"
done < "$W/repos"

while read -r f; do awk -f "$W/tags.awk" "$f" > "$(tagsf "$f")"; done < "$W/html"

necunoscute=0
while read -r f; do
  rel=${f#"$RADACINA"/}
  repo=${rel%%/*}; cale=${rel#*/}
  if awk -F'\t' -v r="$repo" -v c="$cale" '$1==r && $2==c {g=1} END {exit !g}' "$W/docs"; then continue; fi
  case "$cale" in index.html|*/index.html|404.html|google*.html) continue ;; esac
  # pas119 (garda versionata): teme.html e pagina de structura a hub-ului — indexul
  # tematic, generat de scripts/legaturi.sh din subiecte.tsv (temele); publica, in sitemap-hub.xml.
  # Doar in hub: in alt repo, o teme.html ramane necunoscuta (T127).
  [ "$repo" = "$HUBNAME" ] && [ "$cale" = teme.html ] && continue
  # pas130: dovezi.html, la fel — pagina publica a dovezilor, generata de
  # scripts/dovezi.sh din afirmatii.tsv si surse.tsv; doar in hub (T162).
  [ "$repo" = "$HUBNAME" ] && [ "$cale" = dovezi.html ] && continue
  e_intern "$f" && continue
  problema "$rel nu e in manifest (nici structura, nici noindex)"
  necunoscute=$((necunoscute + 1))
done < "$W/html"

lipsa=0
while IFS="$TAB" read -r repo cale limba id col tit; do
  if [ ! -f "$RADACINA/$repo/$cale" ]; then
    problema "$id ($limba): $repo/$cale e in manifest dar nu exista pe disc"
    lipsa=$((lipsa + 1))
  fi
done < "$W/docs"
# santinela: nicio pagina gasita = cautarea s-a stricat, nu un site curat
[ -s "$W/html" ] || { problema "nicio pagina .html gasita sub $RADACINA — cautarea s-a stricat"; necunoscute=1; }
[ "$necunoscute" -eq 0 ] && [ "$lipsa" -eq 0 ] && \
  ok "$(wc -l < "$W/html" | tr -d ' ') pagini pe disc, toate cunoscute; $(wc -l < "$W/docs" | tr -d ' ') fisiere-document prezente"

# ════════════════════════════════════════════════════════════════════
titlu 3 "Fiecare document: titlu, lang, meta, canonical, hreflang, og"
# ════════════════════════════════════════════════════════════════════

: > "$W/descr"
greseli=0
while IFS="$TAB" read -r repo cale limba id col tit; do
  f="$RADACINA/$repo/$cale"
  [ -f "$f" ] || continue
  eu=$(url_of "$repo" "$cale")
  ro_c=$(awk -F'\t' -v i="$id" '$1==i {print $3 "\t" $4}' "$W/m")
  ro_url=$(url_of "${ro_c%%"$TAB"*}" "${ro_c#*"$TAB"}")
  no_c=$(awk -F'\t' -v i="$id" '$1==i {print $3 "\t" $5}' "$W/m")
  no_url=$(url_of "${no_c%%"$TAB"*}" "${no_c#*"$TAB"}")
  [ "$limba" = ro ] && lang_ok=ro || lang_ok=nb
  e="$id ($limba) $repo/$cale"
  before=$(wc -l < "$W/prob")

  t=$(awk -F'\t' '$1=="TITLE" {print $2; exit}' "$(tagsf "$f")")
  [ "$t" = "$tit" ] || problema "$e: <title> difera de manifest"

  l=$(val "$f" html "" "" lang | head -1)
  [ "$l" = "$lang_ok" ] || problema "$e: lang=\"$l\", trebuie \"$lang_ok\""

  e_intern "$f" && problema "$e: document public marcat noindex"

  nd=$(val "$f" meta name description content | wc -l | tr -d ' ')
  if [ "$nd" -ne 1 ]; then
    problema "$e: $nd meta description (trebuie exact 1)"
  else
    printf '%s\t%s\n' "$(val "$f" meta name description content)" "$e" >> "$W/descr"
  fi

  c=$(val "$f" link rel canonical href)
  [ "$c" = "$eu" ] || problema "$e: canonical \"${c:-lipsa}\", trebuie $eu"

  for pereche in "ro $ro_url" "nb $no_url" "x-default $ro_url"; do
    hl=${pereche%% *}; asteptat=${pereche#* }
    h=$(val "$f" link hreflang "$hl" href)
    [ "$h" = "$asteptat" ] || problema "$e: hreflang=\"$hl\" -> \"${h:-lipsa}\", trebuie $asteptat"
  done
  [ -n "$(val "$f" link hreflang no href)" ] && problema "$e: foloseste hreflang=\"no\" — standardul site-ului e \"nb\""

  for p in og:title og:description; do
    [ -n "$(val "$f" meta property "$p" content)" ] || problema "$e: lipseste $p"
  done
  ou=$(val "$f" meta property og:url content)
  [ "$ou" = "$eu" ] || problema "$e: og:url \"${ou:-lipsa}\", trebuie $eu"
  # pas82: imaginea de distribuire, aceeasi pentru tot site-ul (og.png din hub, 1200x630)
  oi=$(val "$f" meta property og:image content)
  [ "$oi" = "$OG_IMG" ] || problema "$e: og:image \"${oi:-lipsa}\", trebuie $OG_IMG"

  [ "$(wc -l < "$W/prob")" -gt "$before" ] && greseli=$((greseli + 1))
done < "$W/docs"
[ "$greseli" -eq 0 ] && ok "toate cele $(wc -l < "$W/docs" | tr -d ' ') fisiere-document sunt complete si coerente"

# descrieri identice intre documente diferite
cut -f1 "$W/descr" | sort | uniq -d > "$W/dup"
if [ -s "$W/dup" ]; then
  while read -r d; do problema "descriere identica in mai multe fisiere: $(echo "$d" | cut -c1-60)..."; done < "$W/dup"
else
  ok "nicio descriere duplicata"
fi
lungi=0
while IFS="$TAB" read -r d e; do
  n=$(printf '%s' "$d" | LC_ALL="$LOCALE_NUM" wc -m | tr -d ' ')
  [ "$n" -gt 160 ] && lungi=$((lungi + 1))
done < "$W/descr"
[ "$lungi" -gt 0 ] && atentie "$lungi descrieri au peste 160 de caractere (Google taie in jur de 155-160)"

# standardul "nb" peste tot, nu doar pe documente: si paginile de intrare
while read -r f; do
  rel=${f#"$RADACINA"/}; repo=${rel%%/*}; cale=${rel#*/}
  awk -F'\t' -v r="$repo" -v c="$cale" '$1==r && $2==c {g=1} END {exit !g}' "$W/docs" && continue
  e_intern "$f" && continue
  [ -n "$(val "$f" link hreflang no href)" ] && problema "$rel: foloseste hreflang=\"no\" — standardul site-ului e \"nb\""
done < "$W/html"

# pas82: og.png trebuie sa existe si sa fie PNG 1200x630 (latimea si inaltimea, din antetul IHDR)
og="$RADACINA/norgedan.github.io/og.png"
if [ ! -f "$og" ]; then
  problema "og.png lipseste din hub — toate documentele trimit la $OG_IMG"
else
  dim=$(od -An -tu1 -j16 -N8 "$og" | awk '{ for (i = 1; i <= NF; i++) b[++n] = $i } END { print b[1]*16777216 + b[2]*65536 + b[3]*256 + b[4] "x" b[5]*16777216 + b[6]*65536 + b[7]*256 + b[8] }')
  sig=$(od -An -c -j1 -N3 "$og" | tr -d ' ')
  if [ "$sig" != PNG ] || [ "$dim" != 1200x630 ]; then
    problema "og.png nu e PNG 1200x630 (gasit: ${sig:-?} ${dim:-?}) — Facebook si LinkedIn il taie sau il ignora"
  else
    ok "og.png: PNG 1200x630, aceeasi imagine pentru toate documentele"
  fi
fi

# pas75: Corpus III descrie prezentul politic, care imbatraneste in saptamani.  Fiecare
# document spune deci, sub titlu, „Stare la” / „Status per” (luna si anul), in elementul
# class="hero-meta-item stare-la".  Lipsa, luna necunoscuta, o data in viitor sau RO si NO
# cu luni diferite = PROBLEMA; mai veche de 3 luni = ATENTIE (de reverificat).
acum=$(( $(date +%Y) * 12 + $(date +%m | sed 's/^0//') - 1 ))
: > "$W/stare"
while IFS="$TAB" read -r repo cale limba id col tit; do
  [ "$col" = corpus3 ] || continue
  f="$RADACINA/$repo/$cale"; [ -f "$f" ] || continue
  v=$(tr '\n' ' ' < "$f" | grep -o 'class="hero-meta-item stare-la"><strong>[^<]*</strong><br>[^<]*' | head -1 | sed 's/.*<br>//')
  if [ -z "$v" ]; then problema "$id ($limba) $repo/$cale: lipseste „Stare la” (class=\"hero-meta-item stare-la\") — Corpus III trebuie datat"; continue; fi
  ym=$(printf '%s\n' "$v" | awk -v l="$limba" '{ m = tolower($1); y = $2 + 0
    n = split(l == "ro" ? "ianuarie februarie martie aprilie mai iunie iulie august septembrie octombrie noiembrie decembrie" : "januar februar mars april mai juni juli august september oktober november desember", L, " ")
    for (i = 1; i <= n; i++) if (L[i] == m && y >= 2000 && y < 2100) { print y * 12 + i - 1; exit } }')
  if [ -z "$ym" ]; then problema "$id ($limba) $repo/$cale: „Stare la” ilizibil: \"$v\" (luna in limba paginii, apoi anul)"; continue; fi
  [ "$ym" -gt "$acum" ] && problema "$id ($limba) $repo/$cale: „Stare la” in viitor: \"$v\""
  [ $((acum - ym)) -ge 3 ] && atentie "$id ($limba): „Stare la $v” — mai vechi de 3 luni, de reverificat"
  printf '%s\t%s\t%s\n' "$id" "$limba" "$ym" >> "$W/stare"
done < "$W/docs"
awk -F'\t' '{ if ($2 == "ro") r[$1] = $3; else n[$1] = $3 } END { for (k in r) if ((k in n) && r[k] != n[k]) print k }' "$W/stare" \
  | while IFS= read -r k; do problema "$k: „Stare la” difera intre RO si NO"; done
nst=$(wc -l < "$W/stare" | tr -d ' ')
[ "$nst" -gt 0 ] || problema "Corpus III: niciun „Stare la” citit (santinela)"
[ "$nst" -gt 0 ] && ok "Corpus III: $nst fisiere datate („Stare la”), RO si NO cu aceeasi luna"
# pas132: legaturile din text se citesc pe fondul inchis.  Pana la pas130, albastrul
# implicit al browserului le facea ilizibile (20 de fisiere); regula CSS de atunci trebuie
# sa ramana in fiecare fisier-document.
ncss=0
while IFS="$TAB" read -r repo cale limba id colectie titlu; do
  f="$RADACINA/$repo/$cale"; [ -f "$f" ] || continue
  if grep -qF 'p a:not([class])' "$f"; then ncss=$((ncss + 1))
  else problema "$repo/$cale: fara regula de culoare pentru legaturile din text (p a:not([class]) — pas130); pe fondul inchis legaturile raman albastre, ilizibile"; fi
done < "$W/docs"
[ "$ncss" -gt 0 ] || problema "[3] niciun fisier-document citit pentru regula legaturilor (santinela)"
[ "$ncss" -eq "$(wc -l < "$W/docs" | tr -d ' ')" ] && ok "legaturile din text: regula de culoare in toate cele $ncss fisiere-document"

# ════════════════════════════════════════════════════════════════════
titlu 4 "Linkuri interne si ancore — tot site-ul, din tag-uri reale"
# ════════════════════════════════════════════════════════════════════

: > "$W/links"
while read -r f; do
  rel=${f#"$RADACINA"/}
  repo=${rel%%/*}; cale=${rel#*/}
  if [ "$repo" = "$HUBNAME" ]; then P="/$cale"; else P="/$repo/$cale"; fi
  awk -v P="$P" -v BASE="$BASE" -v RAD="$RADACINA" -v HUB="$HUB" -v REPOS="$REPOS_FARA_HUB" \
      -f "$W/links.awk" "$(tagsf "$f")" | sed "s|^|$rel$TAB|" >> "$W/links"
done < "$W/html"

rupte=0
while IFS="$TAB" read -r sursa tinta frag orig cale; do
  [ -d "$tinta" ] && tinta="$tinta/index.html"
  if [ ! -f "$tinta" ]; then
    problema "$sursa -> $orig : pagina nu exista"
    rupte=$((rupte + 1)); continue
  fi
  if [ "$frag" != "-" ]; then
    tf=$(tagsf "$tinta")
    if [ -f "$tf" ] && ! awk -F'\t' -v x="$frag" '{for (i=2;i<NF;i+=2) if (($i=="id"||$i=="name") && $(i+1)==x) {g=1; exit}} END {exit !g}' "$tf"; then
      problema "$sursa -> $orig : ancora #$frag nu exista"
      rupte=$((rupte + 1))
    fi
  fi
done < "$W/links"
# santinela: zero trimiteri pe un site cu sute de linkuri = citirea s-a stricat
[ -s "$W/links" ] || { problema "nicio trimitere interna citita — extragerea linkurilor s-a stricat"; rupte=1; }
[ "$rupte" -eq 0 ] && ok "$(wc -l < "$W/links" | tr -d ' ') trimiteri interne, toate ajung la tinta"

# ════════════════════════════════════════════════════════════════════
titlu 5 "Hub-ul prezinta fiecare colectie"
# ════════════════════════════════════════════════════════════════════
# O colectie e prezentata fie document cu document (toate!), fie prin folder.
# Linkuirea partiala e semnul documentului uitat (asa a ramas Doc V NO).

awk -F'\t' -v h="$HUBNAME/index.html" '$1==h {print $5}' "$W/links" | sort -u > "$W/hubl"
greseli=0
for col in $(cut -f2 "$W/m" | awk '!s[$0]++'); do
  repo=$(awk -F'\t' -v c="$col" '$2==c {print $3; exit}' "$W/m")
  if [ "$repo" = "$HUBNAME" ]; then folder="/$col/"; else folder="/$repo/"; fi
  : > "$W/cold"
  awk -F'\t' -v c="$col" '$5==c' "$W/docs" | while IFS="$TAB" read -r r ca li id co ti; do
    u=$(url_of "$r" "$ca"); echo "${u#"$BASE"}" >> "$W/cold"
  done
  total=0; direct=0
  while read -r u; do
    total=$((total + 1))
    [ "$u" = "$folder" ] && continue            # documentul care e chiar pagina folderului
    grep -qxF "$u" "$W/hubl" && direct=$((direct + 1))
  done < "$W/cold"
  fara_folder=$(grep -cvxF "$folder" "$W/cold")
  if [ "$direct" -eq 0 ]; then
    if grep -qxF "$folder" "$W/hubl"; then :; else
      problema "$col: nici documentele, nici folderul $folder nu sunt linkuite din hub"; greseli=1
    fi
  elif [ "$direct" -ne "$fara_folder" ]; then
    problema "$col: hub-ul linkuieste direct $direct din $fara_folder fisiere; lipsesc:"
    while read -r u; do
      [ "$u" = "$folder" ] && continue
      grep -qxF "$u" "$W/hubl" || echo "             $BASE$u"
    done < "$W/cold"
    greseli=1
  fi
done
[ "$greseli" -eq 0 ] && ok "fiecare colectie e prezentata complet (document cu document sau prin folder)"

# ════════════════════════════════════════════════════════════════════
titlu 6 "Sitemap-uri: index, liste, realitate"
# ════════════════════════════════════════════════════════════════════

greseli=0
SMI="$HUB/sitemap.xml"
if [ ! -f "$SMI" ]; then problema "lipseste $HUBNAME/sitemap.xml (indexul)"; greseli=1; fi

sm_of() { if [ "$1" = "$HUBNAME" ]; then echo "$HUB/sitemap-hub.xml"; else echo "$RADACINA/$1/sitemap.xml"; fi; }
smurl_of() { if [ "$1" = "$HUBNAME" ]; then echo "$BASE/sitemap-hub.xml"; else echo "$BASE/$1/sitemap.xml"; fi; }

while read -r repo; do
  sm=$(sm_of "$repo")
  if [ ! -f "$sm" ]; then problema "$repo: lipseste ${sm#"$RADACINA"/}"; greseli=1; continue; fi
  if [ -f "$SMI" ] && ! grep -qF "<loc>$(smurl_of "$repo")</loc>" "$SMI"; then
    problema "$repo: sitemap-ul lui nu e in indexul $HUBNAME/sitemap.xml"; greseli=1
  fi
done < "$W/repos"

# fiecare document in sitemap-ul repo-ului sau
while IFS="$TAB" read -r repo cale limba id col tit; do
  sm=$(sm_of "$repo"); [ -f "$sm" ] || continue
  u=$(url_of "$repo" "$cale")
  grep -qF "<loc>$u</loc>" "$sm" || { problema "$id ($limba): $u lipseste din ${sm#"$RADACINA"/}"; greseli=1; }
done < "$W/docs"

# fiecare <loc> din orice sitemap duce la o pagina reala, publica
for sm in "$HUB/sitemap-hub.xml" $(for r in $REPOS_FARA_HUB; do echo "$RADACINA/$r/sitemap.xml"; done); do
  [ -f "$sm" ] || continue
  # toate <loc> de pe fiecare rand (pas55): un sitemap scris pe un singur rand
  # nu mai ascunde adresele de dinaintea ultimei
  awk '{ s = $0; while ((i = index(s, "<loc>")) > 0) { s = substr(s, i + 5); j = index(s, "</loc>"); if (j == 0) break; print substr(s, 1, j - 1); s = substr(s, j + 6) } }' "$sm" | while read -r u; do
    p=${u#"$BASE"}
    seg=${p#/}; seg=${seg%%/*}
    if [ -n "$seg" ] && echo " $REPOS_FARA_HUB " | grep -qF " $seg "; then f="$RADACINA${p}"; else f="$HUB${p}"; fi
    case "$f" in */) f="${f}index.html" ;; esac
    if [ ! -f "$f" ]; then echo "PROBLEMA ${sm#"$RADACINA"/}: $u nu exista pe disc"
    elif e_intern "$f"; then echo "PROBLEMA ${sm#"$RADACINA"/}: $u e marcat noindex"
    fi
  done
done > "$W/smerr"
if [ -s "$W/smerr" ]; then
  while read -r l; do problema "${l#PROBLEMA }"; done < "$W/smerr"; greseli=1
fi
[ "$greseli" -eq 0 ] && ok "indexul, listele fiecarui repo si fisierele de pe disc se potrivesc"

# ════════════════════════════════════════════════════════════════════
titlu 7 "Formulari retrase — supravietuiesc undeva?"
# ════════════════════════════════════════════════════════════════════
# Tiparele: scripts/retrase.txt.  Paginile interne (noindex) au voie sa le citeze.

if [ ! -f "$RETRASE" ]; then
  atentie "lipseste scripts/retrase.txt — verificarea nu ruleaza"
else
  : > "$W/pub"
  while read -r f; do e_intern "$f" || echo "$f" >> "$W/pub"; done < "$W/html"
  while read -r repo; do
    find "$RADACINA/$repo" -name .git -prune -o -type f -name '*.md' -print >> "$W/pub"
  done < "$W/repos"
  grep -v '^#' "$RETRASE" | grep -v '^[[:space:]]*$' > "$W/tipare"
  # textul normalizat al fiecarei pagini, o singura data (pas55)
  mkdir -p "$W/n7"; : > "$W/pubn"
  while read -r f; do
    n="$W/n7/$(echo "${f#"$RADACINA"/}" | sed 's|/|_|g')"
    text_normalizat "$f" > "$n"; printf '%s\t%s\n' "$f" "$n" >> "$W/pubn"
  done < "$W/pub"
  # tiparele care contin tag-uri (de ex. „sub 50 de dolari</strong>”) au fost gandite
  # pe marcaj: raman confruntate cu textul brut, ca sa nu devina mai largi; celelalte,
  # cu spatiile unificate, pe textul normalizat.
  # pas91: intai, cu un singur grep -F -f pe pagina, se afla ce pagini contin vreun tipar;
  # doar acolo se cauta tipar cu tipar (inainte: un grep pe tipar si pe pagina, ~18.000
  # de procese, 22 s din 47).  Rezultatul e acelasi.
  : > "$W/tip_tn"; : > "$W/tip_m"
  while read -r tipar; do
    case "$tipar" in
      *"<"*) printf '%s\n' "$tipar" >> "$W/tip_m" ;;
      *)     printf '%s\t%s\n' "$tipar" "$(printf '%s' "$tipar" | tr -s ' ')" >> "$W/tip_tn" ;;
    esac
  done < "$W/tipare"
  cut -f2 "$W/tip_tn" > "$W/tip_n"
  while IFS="$TAB" read -r f n; do
    if [ -s "$W/tip_n" ] && grep -q -F -f "$W/tip_n" "$n"; then
      while IFS="$TAB" read -r tipar tn; do grep -qF -- "$tn" "$n" && printf '%s\t%s\n' "$tipar" "${f#"$RADACINA"/}"; done < "$W/tip_tn"
    fi
    if [ -s "$W/tip_m" ] && grep -q -F -f "$W/tip_m" "$f"; then
      while IFS= read -r tipar; do grep -qF -- "$tipar" "$f" && printf '%s\t%s\n' "$tipar" "${f#"$RADACINA"/}"; done < "$W/tip_m"
    fi
  done < "$W/pubn" > "$W/hits7"
  gasit=0
  if [ -s "$W/hits7" ]; then
    while read -r tipar; do
      T7="$tipar" awk -F'\t' '$1 == ENVIRON["T7"] { print $2 }' "$W/hits7" | sort -u > "$W/hit"
      if [ -s "$W/hit" ]; then
        problema "\"$tipar\" apare in:"; sed 's|^|             |' "$W/hit"; gasit=1
      fi
    done < "$W/tipare"
  fi
  [ "$gasit" -eq 0 ] && ok "$(wc -l < "$W/tipare" | tr -d ' ') tipare, nicio formulare retrasa in paginile publice"
  # pas95: capcana de traducere din pas93.  Engl. billion = 10^9 = rom. „miliard”, engl.
  # trillion = 10^12 = rom. „bilion”; rom. „trilion” = 10^18.  Un „bilion” sau „trilion” in
  # textul RO poate fi corect, dar se citeste: doar semnalare.
  : > "$W/scara7"
  while IFS="$TAB" read -r f n; do
    grep -q 'lang="ro"' "$f" || continue
    c7=$(LC_ALL=C grep -o -i -w -E 'bilion|bilioane|bilioanele|trilion|trilioane|trilioanele' "$n" | LC_ALL=C sort -u | tr '\n' ' ')
    [ -n "$c7" ] && printf '%s: %s\n' "${f#"$RADACINA"/}" "$c7" >> "$W/scara7"
  done < "$W/pubn"
  if [ -s "$W/scara7" ]; then
    atentie "„bilion” sau „trilion” in RO — verifica scara (engl. trillion = 10^12 = rom. bilion; rom. trilion = 10^18):"
    sed 's|^|             |' "$W/scara7"
  fi
fi

# ════════════════════════════════════════════════════════════════════
titlu 8 "Cifrele declarate public == cifrele masurate"
# ════════════════════════════════════════════════════════════════════
# Unde se verifica:  hub index.html + README.md  -> intreg site-ul
#                    pagina si README-ul fiecarei colectii -> colectia
# Cuvinte:  "~N" = rotunjit la mie;  "peste N"/"over N" = rotunjit in jos;
#           N simplu = exact (cine scrie o cifra fara ~ afirma precizie).
# Documentele de lucru (status, context) se compara cu totalul site-ului;
# tabloul din status se verifica rand cu rand, pe colectii.
# Documente: "N documente" / "Seks dokumenter" = numarul de perechi.
# Pe hub, cifrele de documente apar in ordinea colectiilor din manifest.

cat > "$W/nr.awk" <<'AWK'
# Cifrele de documente declarate: cuvantul INTREG dinaintea lui
# "documente"/"dokumenter" (sarind peste "de"), cautat intr-un tabel exact.
# Fara regex cu litere multibyte: unele implementari le citesc octet cu octet.
BEGIN {
  n = split("două:2 Două:2 doua:2 Doua:2 trei:3 Trei:3 patru:4 Patru:4 cinci:5 Cinci:5 " \
            "șase:6 Șase:6 sase:6 Sase:6 șapte:7 Șapte:7 sapte:7 Sapte:7 opt:8 Opt:8 " \
            "nouă:9 Nouă:9 noua:9 Noua:9 zece:10 Zece:10 unsprezece:11 Unsprezece:11 " \
            "douăsprezece:12 Douăsprezece:12 doisprezece:12 Doisprezece:12 " \
            "to:2 To:2 tre:3 Tre:3 fire:4 Fire:4 fem:5 Fem:5 seks:6 Seks:6 sju:7 Sju:7 " \
            "åtte:8 Åtte:8 ni:9 Ni:9 ti:10 Ti:10 elleve:11 Elleve:11 tolv:12 Tolv:12", w, " ")
  for (i = 1; i <= n; i++) { k = w[i]; sub(/:.*/, "", k); v = w[i]; sub(/^.*:/, "", v); nr[k] = v }
}
{
  m = split($0, a)
  for (i = 2; i <= m; i++) {
    x = a[i]; sub(/[.,;:!?]$/, "", x)
    if (x != "documente" && x != "dokumenter") continue
    # cifra: doar imediat inainte ("12 documente") — altfel un an ar fi luat drept numar
    c = a[i - 1]; if (c == "de" && i > 2) c = a[i - 2]
    if (c ~ /^[0-9]+$/) { print c; continue }
    # numeral in litere: pana la 5 cuvinte inapoi, oprit la sfarsit de propozitie
    # ("tolv teologiske, vitenskapelige og geopolitiske dokumenter")
    for (j = i - 1; j >= 1 && j >= i - 5; j--) {
      c = a[j]; g = c; sub(/[,;:]$/, "", g)
      if (g in nr) { print nr[g]; break }
      if (c ~ /[.!?]$/) break
    }
  }
}
AWK

# pas91: si cifrele scrise fara separator („196000 de cuvinte”)
RE_CUV='(~|peste |over )?([0-9]{1,3}([. ][0-9]{3})+|[0-9]{4,})( de)? (cuvinte|ord)'
# textul fara tag-uri, cu ghilimelele si parantezele transformate in spatii
decl_docs() {
  sed 's/<[^>]*>/ /g; s/&nbsp;/ /g; s/[("*>]/ /g; s/„/ /g; s/”/ /g; s/«/ /g; s/»/ /g' "$1" | LC_ALL=C sed "s/$NBSP/ /g" | awk -f "$W/nr.awk"
}

rot()  { echo $(( ($1 + 500) / 1000 * 1000 )); }
jos()  { echo $(( $1 / 1000 * 1000 )); }

verifica_cuv() {   # <fisier> <valoare-masurata> <eticheta>
  # pe textul normalizat (pas55): „181&nbsp;000 ord” sau o cifra rupta de un tag
  # nu mai scapa nevazute
  text_normalizat "$1" | grep -oE "$RE_CUV" 2>/dev/null | while read -r dec; do
    cifre=$(echo "$dec" | sed 's/ de cuvinte//; s/ cuvinte//; s/ ord//' | tr -cd '0-9')
    case "$dec" in peste*|over*) tinta=$(jos "$2"); fel="rotunjit in jos" ;;
                   "~"*)         tinta=$(rot "$2"); fel="rotunjit" ;;
                   *)            tinta=$2;          fel="exact" ;; esac
    if [ "$cifre" -eq "$tinta" ]; then echo "OK"
    else echo "PROBLEMA ${1#"$RADACINA"/} declara \"$dec\"; $3 masurat $2 ($fel: $tinta)"; fi
  done
}

cuv_col() { awk -F'\t' -v c="$1" '$1==c {s += $3} END {print s + 0}' "$W/cuv"; }
doc_col() { awk -F'\t' -v c="$1" '$2==c' "$W/m" | wc -l | tr -d ' '; }

: > "$W/nrerr"; : > "$W/nrok"
# site
for f in "$HUB/index.html" "$HUB/README.md"; do
  [ -f "$f" ] || continue
  verifica_cuv "$f" "$TOTAL_CUV" "site-ul intreg:" >> "$W/nrerr"
  decl_docs "$f" > "$W/decl"
  cut -f2 "$W/m" | awk '!s[$0]++' | while read -r c; do doc_col "$c"; done > "$W/real"
  n=$(wc -l < "$W/decl" | tr -d ' ')
  if [ "$n" -gt 0 ]; then
    head -n "$n" "$W/real" > "$W/real_n"
    if cmp -s "$W/decl" "$W/real_n"; then echo OK >> "$W/nrerr"
    else echo "PROBLEMA ${f#"$RADACINA"/}: documente declarate [$(tr '\n' ' ' < "$W/decl")] in ordinea colectiilor, manifestul are [$(tr '\n' ' ' < "$W/real_n")]" >> "$W/nrerr"; fi
  fi
done
# fiecare colectie
for col in $(cut -f2 "$W/m" | awk '!s[$0]++'); do
  repo=$(awk -F'\t' -v c="$col" '$2==c {print $3; exit}' "$W/m")
  if [ "$repo" = "$HUBNAME" ]; then fis="$HUB/$col/index.html"
  else fis="$RADACINA/$repo/index.html $RADACINA/$repo/README.md"; fi
  for f in $fis; do
    [ -f "$f" ] || continue
    verifica_cuv "$f" "$(cuv_col "$col")" "colectia $col:" >> "$W/nrerr"
    real=$(doc_col "$col")
    decl_docs "$f" | while read -r d; do
      if [ "$d" = "$real" ]; then echo OK
      else echo "PROBLEMA ${f#"$RADACINA"/} declara $d documente; colectia $col are $real (perechi RO+NO)"; fi
    done >> "$W/nrerr"
  done
done
# documentele de lucru din hub: orice cifra se compara cu totalul site-ului
TOTAL_DOC=$(wc -l < "$W/m" | tr -d ' ')
for f in "$HUB/status-proiect.html" "$HUB/context-sesiune.html"; do
  [ -f "$f" ] || continue
  verifica_cuv "$f" "$TOTAL_CUV" "site-ul intreg:" >> "$W/nrerr"
  decl_docs "$f" | while read -r d; do
    if [ "$d" = "$TOTAL_DOC" ]; then echo OK
    else echo "PROBLEMA ${f#"$RADACINA"/} declara $d documente; manifestul are $TOTAL_DOC"; fi
  done >> "$W/nrerr"
done

# tabloul din status: un rand pe colectie + TOTAL, fiecare verificat
STATUS="$HUB/status-proiect.html"
if [ -f "$STATUS" ]; then
  sed -n 's|.*<tr data-colectie="\([^"]*\)"><td>.*</td><td>\([0-9]*\)</td><td>~\([0-9.]*\)</td></tr>.*|\1 \2 \3|p' "$STATUS" > "$W/st"
  for col in $(cut -f2 "$W/m" | awk '!s[$0]++') TOTAL; do
    linie=$(awk -v c="$col" '$1==c' "$W/st")
    if [ -z "$linie" ]; then echo "PROBLEMA status-proiect.html: tabloul nu are rand pentru $col"; continue; fi
    set -- $linie
    if [ "$col" = TOTAL ]; then rd=$TOTAL_DOC; rc=$TOTAL_CUV; else rd=$(doc_col "$col"); rc=$(cuv_col "$col"); fi
    if [ "$2" = "$rd" ]; then echo OK
    else echo "PROBLEMA status-proiect.html: tabloul spune $2 documente la $col; manifestul are $rd"; fi
    c=$(echo "$3" | tr -cd '0-9')
    if [ "$c" -eq "$(rot "$rc")" ]; then echo OK
    else echo "PROBLEMA status-proiect.html: tabloul spune ~$3 cuvinte la $col; masurat $rc (rotunjit: $(rot "$rc"))"; fi
  done >> "$W/nrerr"
  awk '{print $1}' "$W/st" | while read -r c; do
    [ "$c" = TOTAL ] && continue
    cut -f2 "$W/m" | grep -qxF "$c" || echo "PROBLEMA status-proiect.html: tabloul are rand pentru $c, care nu e in manifest"
  done >> "$W/nrerr"
else
  echo "PROBLEMA lipseste $HUBNAME/status-proiect.html — tabloul de continuitate" >> "$W/nrerr"
fi

# pas128: cifrele despre garda insasi („N de secțiuni”, „N de teste”), in documentele de
# lucru ale hub-ului.  Auditul din pas126 a gasit „22 de secțiuni” si „125 de teste”
# ramase in urma, nevazute.  Masurat: secțiunile = randurile „titlu N” din garda,
# testele = randurile „t T…” din teste-garda.sh.  Un rand care numeste un pas („pas92”,
# „Pasul 92”) e istorie datata si nu se compara — cifra de atunci ramane a atunci.
# Limita: o cifra curenta pe acelasi rand cu un pas nu e verificata.
# pas138: o sectiune e fie scrisa aici (titlu N), fie mutata in scripts/reguli/ (regula N)
NSECT=$(grep -Ec '^(titlu|regula) [0-9]' "$SCRIPT_DIR/verifica-site.sh")
# pas205: si testele uneltelor din afara garzii (u U..), nu doar ale garzii (t T..)
NTEST=0; [ -f "$SCRIPT_DIR/teste-garda.sh" ] && NTEST=$(grep -c '^[tu] [TU][0-9]' "$SCRIPT_DIR/teste-garda.sh")
# santinela: fara masuratoare, verificarea n-ar vedea nimic
[ "$NSECT" -gt 0 ] && [ "$NTEST" -gt 0 ] || echo "PROBLEMA [8] nu pot masura secțiunile ($NSECT) sau testele ($NTEST) gărzii — cifrele despre gardă nu sunt verificate" >> "$W/nrerr"
RE_GARDA='[0-9]+ (de )?(secțiuni|sectiuni|teste)([^[:alnum:]]|$)'
: > "$W/gardadat"
for f in "$HUB/index.html" "$HUB/README.md" "$HUB/status-proiect.html" "$HUB/context-sesiune.html" "$HUB/ghid-github-norgedan.html"; do
  [ -f "$f" ] || continue
  sed 's/<[^>]*>/ /g; s/&nbsp;/ /g' "$f" | LC_ALL=C sed "s/$NBSP/ /g" | grep -iE 'pas[0-9]|pasul|pasii|pașii' | grep -oE "$RE_GARDA" >> "$W/gardadat"
  sed 's/<[^>]*>/ /g; s/&nbsp;/ /g' "$f" | LC_ALL=C sed "s/$NBSP/ /g" | grep -viE 'pas[0-9]|pasul|pasii|pașii' |
    grep -oE '[0-9]+ (de )?(secțiuni|sectiuni|teste)([^[:alnum:]]|$)' | while read -r nr cuv rest; do
    rest=${rest%[!a-z]}; cuv=${cuv%[!a-z]}   # punctuatia de dupa cuvant nu intra in mesaj
    case "$cuv $rest" in *secți*|*secti*) m=$NSECT; ce="secțiuni (randurile titlu din garda)" ;; *) m=$NTEST; ce="teste (randurile t T din teste-garda.sh)" ;; esac
    if [ "$nr" -eq "$m" ]; then echo OK
    else echo "PROBLEMA ${f#"$RADACINA"/} declara „$nr ${cuv}${rest:+ $rest}” fara pas; masurat $m $ce — aduce cifra la zi sau dateaz-o cu pasul"; fi
  done >> "$W/nrerr"
done

nok=$(grep -c '^OK' "$W/nrerr")
grep '^PROBLEMA' "$W/nrerr" | sort -u | while read -r l; do echo "${l#PROBLEMA }"; done > "$W/nrp"
if [ -s "$W/nrp" ]; then while read -r l; do problema "$l"; done < "$W/nrp"; fi
[ ! -s "$W/nrp" ] && ok "$nok declaratii verificate, toate corespund masuratorii"
[ -s "$W/nrp" ] && [ "$nok" -gt 0 ] && ok "$nok declaratii corespund"
ok "cifrele despre gardă (pas128): masurat $NSECT secțiuni si $NTEST teste; $(wc -l < "$W/gardadat" | tr -d ' ') mențiuni datate cu pasul lor (istorie, necomparate)"

# ════════════════════════════════════════════════════════════════════
titlu 9 "Structura HTML a documentelor"
# ════════════════════════════════════════════════════════════════════

greseli=0
TAG9="html head body section blockquote div p a em strong span ul ol li h1 h2 h3 h4 table tr td th nav header footer main article aside figure pre code"
while IFS="$TAB" read -r repo cale limba id col tit; do
  f="$RADACINA/$repo/$cale"; [ -f "$f" ] || continue
  dez=""
  # din pas55 si tag-urile de text: un <em> sau un <a> neinchis colora sau lega
  # tot restul paginii, nevazut (asa a stat un </em> ratacit in Firul Rosu A)
  # pas91: un singur awk pe document (deschise din tag-uri, inchise din textul brut);
  # inainte, doua procese pe tag si pe document (~2.400), 9 s din 47
  dez=$(awk -F'\t' -v L="$TAG9" '
    BEGIN { n = split(L, t, " "); for (i = 1; i <= n; i++) vrea[t[i]] = 1 }
    FILENAME == ARGV[1] { if ($1 in vrea) d[$1]++; next }
    # pas201: inchiderile se numara si ele fara comentarii, ca deschiderile din tags.awk
    { s = $0; o = ""
      while (s != "") {
        if (inc) { j = index(s, "-->"); if (!j) { s = ""; break }; s = substr(s, j + 3); inc = 0 }
        i = index(s, "<!--"); if (!i) { o = o s; break }
        o = o substr(s, 1, i - 1); s = substr(s, i + 4); inc = 1
      }
      s = o; while (match(s, /<\/[a-z0-9]+>/)) { x = substr(s, RSTART + 2, RLENGTH - 3); if (x in vrea) c[x]++; s = substr(s, RSTART + RLENGTH) } }
    END { for (i = 1; i <= n; i++) { k = t[i]; if (d[k] + 0 != c[k] + 0) printf " %s(%d/%d)", k, d[k], c[k] } }' "$(tagsf "$f")" "$f")
  [ -n "$dez" ] && { problema "$repo/$cale dezechilibrat:$dez"; greseli=1; }
  grep -q '">n<' "$f" && { problema "$repo/$cale: artefact '\">n<' (newline pierdut de sed BSD)"; greseli=1; }
done < "$W/docs"
# pas90: un atribut cu ghilimele simple sau fara ghilimele (style='display:none',
# href=x) nu e citit de nicio verificare — [3], [4], [13], [22] il ocoleau.  Site-ul
# le scrie pe toate intre ghilimele duble; abaterea = PROBLEMA, in orice pagina.
while read -r f; do
  awk -F'\t' -v r="${f#"$RADACINA"/}" '$1 == "!ATR" { print r ": <" $2 "> are un atribut fara ghilimele duble — nicio verificare nu l-ar citi" }' "$(tagsf "$f")"
done < "$W/html" > "$W/atr9"
if [ -s "$W/atr9" ]; then while IFS= read -r l; do problema "$l"; done < "$W/atr9"; greseli=1; fi
[ "$greseli" -eq 0 ] && ok "tag-uri echilibrate, toate atributele intre ghilimele duble, niciun artefact sed"

# ════════════════════════════════════════════════════════════════════
titlu 10 "ADN-ul fiecarui repo: fisiere de baza si garda pre-push"
# ════════════════════════════════════════════════════════════════════

REF_HOOK="$HUB/scripts/hooks/pre-push"
REF_WF="$HUB/.github/workflows/verifica.yml"
ZIL_WF="$HUB/.github/workflows/zilnic.yml"
ref_wf=""; [ -f "$REF_WF" ] && ref_wf=$(cksum < "$REF_WF")
REF_LIC="$HUB/LICENSE"
ref_lic=""; [ -f "$REF_LIC" ] && ref_lic=$(cksum < "$REF_LIC")
if [ -f "$REF_LIC" ] && ! grep -qF "Creative Commons Attribution 4.0 International Public License" "$REF_LIC"; then
  problema "$HUBNAME/LICENSE nu e textul oficial CC BY 4.0 — GitHub nu-l poate recunoaste"
fi
# sectiunea de licenta din README: identica peste tot (de la titlu pana la marcaj)
bloc_lic() { sed -n '/^## Licență · Lisens$/,/^<!-- sfarsit licenta -->$/p' "$1"; }
ref_bloc=""; [ -f "$HUB/README.md" ] && ref_bloc=$(bloc_lic "$HUB/README.md" | cksum)
ref_sum=""; [ -f "$REF_HOOK" ] && ref_sum=$(cksum < "$REF_HOOK")
greseli=0
while read -r repo; do
  d="$RADACINA/$repo"; [ -d "$d" ] || continue
  lipsa=""
  for x in README.md LICENSE .gitignore .nojekyll; do [ -f "$d/$x" ] || lipsa="$lipsa $x"; done
  [ "$repo" = "$HUBNAME" ] && for x in robots.txt 404.html sitemap.xml sitemap-hub.xml; do [ -f "$d/$x" ] || lipsa="$lipsa $x"; done
  [ -n "$lipsa" ] && { problema "$repo: lipseste$lipsa"; greseli=1; }

  # radacina: doar ce e permis. Fisierele-fantoma (main pe 15 sept,
  # FETCH_HEAD pe 27 sept) apar din comenzi taiate la lipire; comise, raman.
  dirs_ok=$(awk -F'\t' -v r="$repo" '$3==r {print $4; print $5}' "$W/m" | sed -n 's|/.*||p' | sort -u | tr '\n' ' ')
  for x in "$d"/* "$d"/.[!.]*; do
    [ -e "$x" ] || continue
    b=$(basename "$x")
    case "$b" in
      .git|.github|.gitignore|.nojekyll|LICENSE|README.md|sitemap.xml|scripts|*.html) continue ;;
    esac
    if [ "$repo" = "$HUBNAME" ]; then
      case "$b" in robots.txt|sitemap-hub.xml|asculta.js|og.png) continue ;; esac
    fi
    if [ -d "$x" ] && echo " $dirs_ok " | grep -qF " $b "; then continue; fi
    problema "$repo: \"$b\" nu are ce cauta in radacina (fisier-fantoma sau uitat?)"; greseli=1
  done

  if [ -f "$d/LICENSE" ] && [ "$(cksum < "$d/LICENSE")" != "$ref_lic" ]; then
    problema "$repo: LICENSE difera de cea din hub (trebuie identice, textul oficial)"; greseli=1
  fi
  if [ -f "$d/README.md" ]; then
    if [ -z "$(bloc_lic "$d/README.md")" ]; then
      problema "$repo: README.md nu are sectiunea \"## Licență · Lisens\" (cu marcajul de sfarsit)"; greseli=1
    elif [ "$(bloc_lic "$d/README.md" | cksum)" != "$ref_bloc" ]; then
      problema "$repo: sectiunea de licenta din README difera de cea din hub"; greseli=1
    fi
  fi
  # a doua plasa: workflow-ul CI, identic peste tot
  if [ ! -f "$d/.github/workflows/verifica.yml" ]; then
    problema "$repo: nu are .github/workflows/verifica.yml (CI)"; greseli=1
  elif [ "$(cksum < "$d/.github/workflows/verifica.yml")" != "$ref_wf" ]; then
    problema "$repo: workflow-ul CI difera de cel din hub (trebuie identice)"; greseli=1
  fi
  # pas274 (P32): GitHub opreste un workflow programat dupa 60 de zile fara activitate in repo - cu tot
  # cu rularea la push si cu publicarea.  Programul sta doar in zilnic.yml, doar in hub.
  for x in "$d"/.github/workflows/*; do
    [ -f "$x" ] || continue
    b=${x##*/}
    case "$repo/$b" in */verifica.yml|"$HUBNAME/zilnic.yml") ;; *) problema "$repo: .github/workflows/$b nu e cunoscut (doar verifica.yml, iar in hub si zilnic.yml)"; greseli=1 ;; esac
    if [ "$b" != zilnic.yml ] && grep -qE '^[[:space:]]*["'"'"']?schedule["'"'"']?[[:space:]]*:' "$x"; then
      problema "$repo: $b are „schedule” — dupa 60 de zile fara activitate, GitHub l-ar opri cu totul, si la push; programul sta doar in zilnic.yml, in hub"; greseli=1
    fi
  done


  h="$d/scripts/hooks/pre-push"
  if [ ! -f "$h" ]; then problema "$repo: nu are scripts/hooks/pre-push"; greseli=1
  else
    [ -x "$h" ] || { problema "$repo: hook-ul nu e executabil"; greseli=1; }
    [ "$(cksum < "$h")" = "$ref_sum" ] || { problema "$repo: hook-ul difera de cel din hub (trebuie identice)"; greseli=1; }
  fi
  # ce urmeaza tine de clona locala — in CI nu exista, deci nu se verifica acolo
  if [ "$MOD" != ci ]; then
    hp=$(git -C "$d" config --get core.hooksPath 2>/dev/null)
    # pas141: poarta noua e paznicul din afara repo-urilor (<radacina>/.norgedan/hooks), care
    # verifica sigiliul si abia apoi cheama hook-ul din clona; poarta veche inca e primita,
    # cu semnal, pana e instalat paznicul.
    case "$hp" in
      "$RADACINA/.norgedan/hooks")
        [ -x "$RADACINA/.norgedan/hooks/pre-push" ] || { problema "$repo: poarta $hp/pre-push lipseste sau nu e executabila — push-ul ar trece fara garda"; greseli=1; } ;;
      scripts/hooks) atentie "$repo: poarta veche (core.hooksPath=scripts/hooks) — garda ruleaza, dar fara paznic si sigiliu: git config core.hooksPath $RADACINA/.norgedan/hooks" ;;
      *) problema "$repo: garda inactiva (core.hooksPath=\"${hp:-nesetat}\")"; greseli=1 ;;
    esac
    # identitatea cu care se fac commit-urile: adresa noreply, nu emailul personal
    em=$(git -C "$d" config --get user.email 2>/dev/null)
    case "$em" in
      *@users.noreply.github.com) ;;
      *) problema "$repo: commit-urile s-ar face cu <${em:-nesetat}> — trebuie adresa noreply GitHub"; greseli=1 ;;
    esac
    # push-ul prin SSH (cheie cu parola), nu prin HTTPS cu token in text clar
    pu=$(git -C "$d" remote get-url --push origin 2>/dev/null)
    [ "$pu" = "git@github.com:norgedan/$repo.git" ] || { problema "$repo: push-ul merge spre \"${pu:-nimic}\" — trebuie git@github.com:norgedan/$repo.git (SSH)"; greseli=1; }
  fi

  # pas265 (P7c, I20): niciun rest de lucru urmarit de git; la pas264, un .pyc a ajuns intr-un commit
  git -C "$d" ls-files > "$W/urm10" 2>/dev/null
  if [ ! -s "$W/urm10" ]; then problema "$repo: nu pot citi lista fisierelor urmarite de git — resturile de lucru nu s-au verificat"; greseli=1
  else
    grep -E -e "$REST_LUCRU" "$W/urm10" > "$W/rest10"
    while IFS= read -r x; do problema "$repo: „$x” e un rest de lucru urmarit de git (git rm --cached, apoi commit)"; greseli=1; done < "$W/rest10"
  fi

  for v in scripts/verifica.sh scripts/verifica-hub.sh; do
    [ -f "$d/$v" ] && { problema "$repo: $v inca exista — verificarea trebuie sa aiba o singura sursa"; greseli=1; }
  done
done < "$W/repos"
for x in scripts/__pycache__/x scripts/x.pyc; do   # pas265: scripturile Python stau doar in hub
  git -C "$HUB" check-ignore -q --no-index "$x" || { problema "$HUBNAME: .gitignore nu refuza $x — un rest de la Python ar intra la „git add -A”"; greseli=1; }
done
# pas92: actiunile din workflow fixate pe commit.  O eticheta (@v6) poate fi mutata
# pe alt cod de oricine o controleaza; un commit de 40 de caractere hexazecimale nu.
# Workflow-urile sunt identice (mai sus), deci se citeste o data, cel din hub, si zilnic.yml (pas274).
# Versiunea se scrie in comentariu (# v6.1.0), ca un om sa stie ce ruleaza.
# Santinela: un workflow in care nu se citeste niciun „uses:” = PROBLEMA.
for x10 in "$REF_WF" "$ZIL_WF"; do
  [ -f "$x10" ] || continue
  awk '
    { l = $0; sub(/^[[:space:]]*-?[[:space:]]*/, "", l) }
    l !~ /^uses:/ { next }
    { n++; v = l; sub(/^uses:[[:space:]]*/, "", v)
      c = ""; if (index(v, "#") > 0) { c = substr(v, index(v, "#") + 1); v = substr(v, 1, index(v, "#") - 1) }
      sub(/[[:space:]]+$/, "", v); gsub(/["\047]/, "", v); gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
      a = index(v, "@"); s = a ? substr(v, a + 1) : ""
      if (a == 0 || length(s) != 40 || s !~ /^[0-9a-f]+$/)
        print "P\trandul " NR ": \"" v "\" nu e fixat pe commit (40 de caractere hexazecimale dupa @)"
      else if (c !~ /^v[0-9]/)
        print "A\trandul " NR ": \"" v "\" fixat, dar fara versiunea in comentariu (# vX.Y.Z)" }
    END { if (n + 0 == 0) print "P\tniciun \"uses:\" citit — santinela" ; else print "N\t" n }' "$x10" > "$W/uses10u"
  cat "$W/uses10u" >> "$W/uses10"
  while IFS="$(printf '\t')" read -r k m; do
    case "$k" in
      P) problema "${x10##*/}, $m"; greseli=1 ;;
      A) atentie "${x10##*/}, $m" ;;
    esac
  done < "$W/uses10u"
done
# pas274 (P32): verificarea zilnica exista, e programata, nu publica si face exact pasii celei de la push
pasi10() { awk '/^ *# >>> pasii comuni/ { f = 1; a++; next } /^ *# <<< pasii comuni/ { f = 0; z++; next } f { n++; print } END { if (a != 1 || z != 1 || n < 10) print "STRICAT " FILENAME }' "$1"; }
if [ ! -f "$ZIL_WF" ]; then problema "$HUBNAME: nu are .github/workflows/zilnic.yml — nimeni nu mai verifica site-ul zilnic"; greseli=1
elif [ -f "$REF_WF" ]; then
  grep -qE '^    - cron: "[0-9]+ [0-9]+ \* \* \*"$' "$ZIL_WF" && grep -q '^  schedule:$' "$ZIL_WF" || { problema "zilnic.yml: fara „schedule” cu o rulare pe zi — nimeni nu mai verifica site-ul zilnic"; greseli=1; }
  grep -qE 'deploy-pages|: write' "$ZIL_WF" && { problema "zilnic.yml: publica sau are drept de scriere — rularea zilnica doar verifica"; greseli=1; }
  pasi10 "$REF_WF" > "$W/pasi10a"; pasi10 "$ZIL_WF" > "$W/pasi10b"
  if grep -q '^STRICAT' "$W/pasi10a" "$W/pasi10b"; then problema "verifica.yml sau zilnic.yml: nu gasesc pasii comuni (intre „>>>” si „<<<”) — nu s-au comparat"; greseli=1
  elif ! cmp -s "$W/pasi10a" "$W/pasi10b"; then problema "zilnic.yml nu face aceiasi pasi ca verifica.yml — pasii comuni difera"; greseli=1; fi
fi
if [ "$MOD" != ci ]; then
  ch=$(git config --global --get credential.helper 2>/dev/null)
  [ -n "$ch" ] && atentie "credential.helper=\"$ch\" — parolele/tokenurile s-ar salva din nou pe disc; push-ul merge prin SSH"
fi
# pas139: regulile mutate si biblioteca — fiecare fisier din registru, cu amprenta lui; niciun
# .sh nedeclarat.  Registrul insusi il pazeste sigiliul lui Bogdan ([24]); martorul din jurnal,
# care facea acelasi lucru mai slab (il scria patch-ul), a fost scos in pas227 (B13).
rg_n=0; rg_g=0
if [ ! -s "$REGULI" ]; then problema "scripts/reguli/reguli.tsv lipseste sau e gol"; rg_g=1
else
  grep -v '^#' "$REGULI" | grep -v '^[[:space:]]*$' > "$W/rg.lst"
  while IFS="$TAB" read -r rg_k rg_f rg_t rg_a; do
    rg_n=$((rg_n + 1))
    if [ ! -s "$SCRIPT_DIR/$rg_f" ]; then problema "reguli.tsv: scripts/$rg_f lipseste sau e gol"; rg_g=1
    elif [ "$(sha_fis "$SCRIPT_DIR/$rg_f")" != "$rg_a" ]; then problema "scripts/$rg_f: amprenta difera de cea din reguli.tsv — schimbare neinregistrata (schimbare voita: sh scripts/verifica-site.sh --reguli)"; rg_g=1; fi
  done < "$W/rg.lst"
  for rg_x in "$SCRIPT_DIR"/reguli/*.sh; do
    [ -f "$rg_x" ] || continue
    cut -f2 "$W/rg.lst" | grep -qx "reguli/${rg_x##*/}" || { problema "scripts/reguli/${rg_x##*/} nu e in reguli.tsv — o regula nedeclarata nu ruleaza"; rg_g=1; }
  done
  cut -f2 "$W/rg.lst" | grep -qx "lib.awk" || { problema "reguli.tsv: lipseste randul bibliotecii lib.awk"; rg_g=1; }
  rg_m="registrul insusi, pazit de sigiliu ([24])"
fi
[ "$rg_g" -eq 0 ] && ok "regulile mutate si biblioteca: $rg_n fisiere, fiecare cu amprenta din reguli.tsv; $rg_m"
[ "$greseli" -eq 0 ] && ok "toate repo-urile au fisierele de baza si aceeasi garda activa; $(awk -F'\t' '$1 == "N" { s += $2 } END { print s + 0 }' "$W/uses10" 2>/dev/null) actiuni in workflow-uri, toate fixate pe commit"

# ════════════════════════════════════════════════════════════════════
titlu 11 "Starea git: ce verific e ce se publica"
# ════════════════════════════════════════════════════════════════════
# Mod manual:  doar ATENTIE (esti in mijlocul lucrului), fara retea.
# Mod --push:  arbori curati obligatoriu; nimic in urma fata de GitHub;
#              commit-uri nepublicate in alte repo-uri = ATENTIE.

greseli=0
# pas90: variabilele suitei de teste inlocuiesc reteaua cu fisiere locale ([12], --surse).
# La push nu au ce cauta: o variabila uitata in profil ar ocoli verificarea fara urma.
if [ "$MOD" = push ]; then
  [ -n "${NORGEDAN_API_DIR:-}" ] && { problema "variabila de test NORGEDAN_API_DIR e setata la push — [12] ar citi fisiere locale in loc de GitHub (unset NORGEDAN_API_DIR)"; greseli=1; }
  [ -n "${NORGEDAN_SURSE_DIR:-}" ] && { problema "variabila de test NORGEDAN_SURSE_DIR e setata la push (unset NORGEDAN_SURSE_DIR)"; greseli=1; }
fi
[ "$MOD" = ci ] && echo "  (sarit in CI — starea clonelor locale nu exista pe server)"
[ "$MOD" = ci ] || while read -r repo; do
  d="$RADACINA/$repo"; [ -d "$d/.git" ] || continue
  br=$(git -C "$d" rev-parse --abbrev-ref HEAD 2>/dev/null)
  [ "$br" = "main" ] || { problema "$repo: pe ramura \"$br\", nu pe main"; greseli=1; continue; }
  if [ -n "$(git -C "$d" status --porcelain)" ]; then
    if [ "$MOD" = push ]; then problema "$repo: modificari necomise — verificarea n-ar vedea ce se publica"; greseli=1
    else atentie "$repo: modificari necomise (inainte de push trebuie comise)"; fi
  fi
  if [ "$MOD" = push ]; then
    git -C "$d" fetch -q origin 2>/dev/null || { problema "$repo: nu pot aduce starea de pe GitHub"; greseli=1; continue; }
  fi
  git -C "$d" rev-parse -q --verify origin/main >/dev/null || continue
  urma=$(git -C "$d" rev-list --count HEAD..origin/main)
  ainte=$(git -C "$d" rev-list --count origin/main..HEAD)
  if [ "$urma" -gt 0 ]; then
    if [ "$MOD" = push ]; then problema "$repo: $urma commit(uri) pe GitHub pe care clona nu le are — git pull"; greseli=1
    else atentie "$repo: in urma cu $urma commit(uri) la ultima aducere — git pull"; fi
  fi
  if [ "$ainte" -gt 0 ] && [ "$repo" != "$PUSH_REPO" ]; then
    atentie "$repo: $ainte commit(uri) nepublicate — publica-le si pe ele, altfel site-ul live ramane incoerent"
  fi
done < "$W/repos"
# ce pleaca spre main trebuie sa fie exact HEAD-ul verificat (pas55): altfel un
# „git push origin alta-ramura:main” ar publica un commit pe care verificarea nu l-a vazut
if [ "$MOD" = push ] && [ -s "$W/pushin" ]; then
  cap=$(git -C "$RADACINA/$PUSH_REPO" rev-parse HEAD 2>/dev/null)
  while read -r lref lsha rref rsha; do
    [ "$rref" = refs/heads/main ] || continue
    case "$lsha" in
      *[!0]*) [ "$lsha" = "$cap" ] || { problema "$PUSH_REPO: spre main pleaca $(echo "$lsha" | cut -c1-7), dar verificarea a vazut HEAD $(echo "$cap" | cut -c1-7) — push doar din HEAD: git push"; greseli=1; } ;;
      *)      problema "$PUSH_REPO: push-ul ar sterge ramura main de pe GitHub"; greseli=1 ;;
    esac
  done < "$W/pushin"
fi
[ "$greseli" -eq 0 ] && ok "nicio clona in urma fata de GitHub; arborii verificati sunt cei care se publica"

# Jurnalul privat (din 20 oct 2026): DOCUMENTARE.md nu se scrie automat — hotararile
# si motivele nu le stie masina — dar nu are voie sa ramana in urma nevazut.
# Doar local (in CI repo-ul privat nu exista si nu trebuie sa existe); citeste doar
# DATELE din tabelul „Istoricul acestui document” (randuri "| AAAA-LL-ZZ |"), nu
# continutul.  Din pas68: jurnalul trebuie sa pomeneasca ultimul pas din hub (pasNN).
JURNAL="${NORGEDAN_JURNAL:-$RADACINA/norgedan-jurnal}"
if [ "$MOD" != ci ] && [ "$MOD" != tablou ]; then
  if [ ! -f "$JURNAL/DOCUMENTARE.md" ]; then
    atentie "nu gasesc $JURNAL/DOCUMENTARE.md — jurnalul proiectului nu poate fi urmarit"
  else
    jd=$(grep -o '^| 20[0-9][0-9]-[01][0-9]-[0-3][0-9] |' "$JURNAL/DOCUMENTARE.md" | tr -d '| ' | sort | tail -1)
    # Din pas68: nu se mai compara datele — un pas comis dupa miezul noptii parea „in urma”
    # desi jurnalul era la zi.  Se cauta numele pasului (cuvant intreg) in jurnal.
    # (Pas64: subiectul se ia separat, fara ${hp#*|}, care nu merge pe ksh-ul OpenBSD.)
    hs=$(git -C "$HUB" log -1 --grep='^pas[0-9]' --format='%s' 2>/dev/null | cut -d: -f1)
    if [ -z "$jd" ]; then
      atentie "DOCUMENTARE.md nu are nicio data in „Istoricul acestui document” — nu se poate spune daca e la zi"
    elif [ -n "$hs" ] && ! grep -q -w -- "$hs" "$JURNAL/DOCUMENTARE.md"; then
      atentie "DOCUMENTARE.md a ramas in urma: ultimul pas din hub ($hs) nu apare in jurnal (ultima intrare: $jd) — de adus la zi in norgedan-jurnal"
    fi
    # pas276 (P50, aprobat de Bogdan pe 2 ian. 2027; ia locul regulii vechi 42): din trei pasi, cel putin doi
    # sunt de continut.  Eticheta de la inceputul randului din jurnal („pasNNN [structura]”, „pasNNN [continut]”);
    # un pas e de continut daca eticheta contine „con”.  In text pot fi pomeniti si alti pasi: nu se numara.
    # Se numara de la primul pas de dupa pas276; sub trei pasi, tace.
    al=$(grep -E '^\| 20[0-9][0-9]-[01][0-9]-[0-3][0-9]' "$JURNAL/DOCUMENTARE.md" | sed -n 's/^| [^|]*| \(pas[0-9][0-9]*[a-z]* \[[^]]*\]\).*/\1/p' |
      awk '{ n = $1; gsub(/[^0-9]/, "", n); if (n + 0 > 276) print }' | tail -n 3)
    if [ "$(printf '%s\n' "$al" | grep -c '\[')" -eq 3 ] && [ "$(printf '%s\n' "$al" | grep -c '\[[^]]*con')" -lt 2 ]; then
      atentie "doi pasi de continut la unul de structura: ultimii trei ($(printf '%s\n' "$al" | cut -d' ' -f1 | tr '\n' ' ' | sed 's/ $//')) nu se tin de ritm — urmeaza un capitol intreg"
    fi
    if [ -d "$JURNAL/.git" ]; then
      [ -n "$(git -C "$JURNAL" status --porcelain)" ] && atentie "norgedan-jurnal: modificari necomise"
      if git -C "$JURNAL" rev-parse -q --verify origin/main >/dev/null; then
        jn=$(git -C "$JURNAL" rev-list --count origin/main..HEAD)
        [ "$jn" -gt 0 ] && atentie "norgedan-jurnal: $jn commit(uri) neimpinse pe GitHub (repo-ul privat e copia de siguranta)"
      fi
    fi
  fi
fi

# ════════════════════════════════════════════════════════════════════
titlu 12 "Pagina GitHub a fiecarui repo (About) == scripts/about.tsv"
# ════════════════════════════════════════════════════════════════════
# Descrierea, website-ul si topics se vad primele pe GitHub.  Au continut
# cifra retrasa "~220.000" timp de 9 zile, nevazute de nicio verificare.
# Retea: doar la push si cu --github.  API indisponibil = ATENTIE, nu blocaj.

api_get() {   # <repo> <fisier>
  if [ -n "${NORGEDAN_API_DIR:-}" ]; then cp "$NORGEDAN_API_DIR/$1.json" "$2" 2>/dev/null; return; fi
  u="https://api.github.com/repos/norgedan/$1"
  if command -v curl >/dev/null 2>&1; then
    # in GitHub Actions: tokenul automat, fara limita de 60 de cereri/ora
    if [ -n "${GITHUB_TOKEN:-}" ]; then curl -fsS -H "Authorization: Bearer $GITHUB_TOKEN" -o "$2" "$u" 2>/dev/null
    else curl -fsS -o "$2" "$u" 2>/dev/null; fi
  else ftp -V -o "$2" "$u" >/dev/null 2>&1; fi
}
# GitHub trimite JSON compact unor clienti (ftp) si formatat altora (curl):
# "cheie":"v" sau "cheie": "v", liste pe o linie sau pe mai multe.
# De aceea: tot fisierul pe o singura linie, spatii permise in jurul lui ":".
json_1l()  { tr '\n\r' '  ' < "$1"; }
json_str() { json_1l "$2" | grep -o "\"$1\"[ ]*:[ ]*\"[^\"]*\"" | head -1 | sed "s/^\"$1\"[ ]*:[ ]*\"//; s/\"\$//"; }
json_bool() { json_1l "$2" | grep -o "\"$1\"[ ]*:[ ]*[a-z]*" | head -1 | sed "s/^\"$1\"[ ]*:[ ]*//"; }
topics_of() { json_1l "$1" | grep -o '"topics"[ ]*:[ ]*\[[^]]*\]' | sed 's/^"topics"[ ]*:[ ]*\[//; s/\]$//; s/[" ]//g' | tr ',' '\n' | grep -v '^$' | sort | tr '\n' ','; }

if [ "$MOD" != push ] && [ "$MOD" != github ] && [ "$MOD" != ci ]; then
  echo "  (sarit fara retea — ruleaza cu --github; la push ruleaza singur)"
elif [ ! -f "$ABOUT" ]; then
  problema "lipseste scripts/about.tsv — sursa paginilor GitHub"
else
  grep -v '^#' "$ABOUT" | grep -v '^[[:space:]]*$' > "$W/about"
  greseli=0; npg=0; nramura=0; ncitite=0
  while read -r repo; do
    linie=$(awk -F'\t' -v r="$repo" '$1==r' "$W/about")
    if [ -z "$linie" ]; then problema "$repo: nu are rand in scripts/about.tsv"; greseli=1; continue; fi
    printf '%s\n' "$linie" | awk -F'\t' 'NF!=4 {exit 1}' || { problema "$repo: randul din about.tsv nu are 4 coloane"; greseli=1; continue; }
    d_ok=$(printf '%s\n' "$linie" | cut -f2); w_ok=$(printf '%s\n' "$linie" | cut -f3)
    t_ok=$(printf '%s\n' "$linie" | cut -f4 | tr ',' '\n' | grep -v '^$' | sort | tr '\n' ',')
    if ! api_get "$repo" "$W/api.json" || ! grep -q '"full_name"' "$W/api.json"; then
      atentie "$repo: pagina GitHub nu poate fi citita acum (retea sau limita API) — verificare sarita"; continue
    fi
    ncitite=$((ncitite + 1))
    d=$(json_str description "$W/api.json"); w=$(json_str homepage "$W/api.json"); t=$(topics_of "$W/api.json")
    [ "$d" = "$d_ok" ] || { problema "$repo: descrierea de pe GitHub difera de about.tsv"; echo "             GitHub:    ${d:-(goala)}"; echo "             about.tsv: $d_ok"; greseli=1; }
    [ "$w" = "$w_ok" ] || { problema "$repo: website-ul de pe GitHub e \"${w:-gol}\", trebuie $w_ok"; greseli=1; }
    [ "$t" = "$t_ok" ] || { problema "$repo: topics pe GitHub [${t%,}], trebuie [${t_ok%,}]"; greseli=1; }
    for f in has_wiki has_projects; do
      [ "$(json_bool $f "$W/api.json")" = "false" ] || { problema "$repo: ${f#has_} activ pe GitHub, dar nefolosit — Settings, Features"; greseli=1; }
    done
    # publicarea: doar prin GitHub Actions, adica doar dupa jobul "verifica"
    # (build_type "legacy" = Pages publica direct din ramura, ocolind verificarea).
    # Doar cu token (in GitHub Actions): fara token, GitHub nu arata sursa
    # publicarii, iar cererea in plus ar consuma limita de 60 de cereri/ora.
    if [ -n "${GITHUB_TOKEN:-}${NORGEDAN_API_DIR:-}" ] && api_get "$repo/pages" "$W/pages.json" && grep -q '"build_type"' "$W/pages.json"; then
      npg=$((npg + 1)); bt=$(json_str build_type "$W/pages.json")
      if [ "$bt" != workflow ]; then
        nramura=$((nramura + 1))
        atentie "$repo: GitHub Pages publica direct din ramura (\"$bt\"), ocolind verificarea — Settings, Pages, Source: GitHub Actions"
      fi
    fi
    sp=$(json_str spdx_id "$W/api.json")
    [ "$sp" = "CC-BY-4.0" ] || atentie "$repo: GitHub vede licenta ca \"${sp:-nimic}\" — daca LICENSE tocmai s-a schimbat, GitHub o recalculeaza dupa push"
  done < "$W/repos"
  awk -F'\t' '{print $1}' "$W/about" | while read -r r; do
    grep -qxF "$r" "$W/repos" || echo "$r"
  done > "$W/aboutx"
  while read -r r; do problema "about.tsv are rand pentru $r, care nu e repo al site-ului"; greseli=1; done < "$W/aboutx"
  [ "$greseli" -eq 0 ] && [ "$ncitite" -gt 0 ] && ok "paginile GitHub corespund about.tsv (descriere, website, topics, fara wiki/projects) — $ncitite din $(wc -l < "$W/repos" | tr -d ' ') citite"
  [ "$npg" -gt 0 ] && [ "$nramura" -eq 0 ] && ok "publicarea trece prin verificare (GitHub Actions) in toate cele $npg repo-uri citite"
fi

# ════════════════════════════════════════════════════════════════════
titlu 13 "Afirmatiile: registru, perechi RO-NO, datoria de verificare"
# ════════════════════════════════════════════════════════════════════
# Sectiunile 1-12 verifica forma.  Aceasta tine evidenta faptelor: nu poate
# judeca adevarul, dar nu lasa nicio afirmatie fara eticheta, sursa si decizie.
#   scripts/afirmatii.tsv         registrul (formatul: in capul fisierului)
#   <span data-afirmatie="id">    afirmatia, marcata pe locul ei, in RO si in NO
#   scripts/certitudini.txt       cuvinte de certitudine cautate in textul nemarcat
#   scripts/certitudini-ok.txt    fragmente citite si acceptate
# PROBLEMA doar pentru ce masina judeca sigur: registru stricat, id necunoscut
# sau nefolosit, marcaj pe alt tag, afirmatie prezenta intr-o singura limba.
# Datoria de verificare si detectorul = ATENTIE: amandoua cer judecata umana.

# paginile publice (fara noindex), ca la [7]
: > "$W/pub13"
# pas130: dovezi.html repeta textul afirmatiilor deja marcate in pagini, fara marcaj; nu
# intra aici (detectorul de certitudine ar citi a doua oara aceleasi afirmatii).  Ea se
# verifica intreaga, prin regenerare din registre (mai jos, in aceasta sectiune).
while read -r f; do [ "$f" = "$HUB/dovezi.html" ] && continue; e_intern "$f" || echo "$f" >> "$W/pub13"; done < "$W/html"

# marcajele din pagini, citite din tag-uri reale:  id TAB fisier TAB tag
: > "$W/afuz"
while read -r f; do
  awk -F'\t' -v r="${f#"$RADACINA"/}" \
    '{for (i = 2; i < NF; i += 2) if ($i == "data-afirmatie") print $(i + 1) "\t" r "\t" $1}' \
    "$(tagsf "$f")" >> "$W/afuz"
done < "$W/pub13"

greseli=0
: > "$W/af"
if [ ! -f "$AFIRMATII" ]; then
  atentie "lipseste scripts/afirmatii.tsv — registrul nu poate fi verificat"
else
  grep -v '^#' "$AFIRMATII" | grep -v '^[[:space:]]*$' > "$W/af"
  # pas95: data trebuie sa existe in calendar (2027-19-39 trecea)
  awk -F'\t' "$LIB_AWK"'
    NF != 8 { print "rand " NR ": " NF " coloane, trebuie 8"; next }
    {
      for (i = 1; i <= 8; i++) if ($i == "") print "rand " NR ": coloana " i " e goala (fara continut se scrie -)"
      if ($8 != "-" && !dataok($8)) print $1 ": reverifica \"" $8 "\" — trebuie o data reala AAAA-LL-ZZ sau -"
      if ($1 !~ /^[a-z0-9][a-z0-9-]*$/) print "rand " NR ": id \"" $1 "\" — doar litere mici fara diacritice, cifre si -"
      if (id[$1]++) print "id duplicat: " $1
      if ($2 != "FAPT" && $2 != "ESTIMARE" && $2 != "INTERPRETARE" && $2 != "CREDINTA")
        print $1 ": eticheta \"" $2 "\" — trebuie FAPT, ESTIMARE, INTERPRETARE sau CREDINTA"
      if ($3 != "verificat" && $3 != "de-verificat" && $3 != "de-corectat")
        print $1 ": stare \"" $3 "\" — trebuie verificat, de-verificat sau de-corectat"
      if ($3 == "verificat" && $2 != "CREDINTA" && $5 == "-") print $1 ": e verificat, dar nu are sursa"
      if ($3 == "verificat" && ($2 == "FAPT" || $2 == "ESTIMARE") && $6 == "-") print $1 ": e verificat, dar nu are anul sursei"
    }' "$W/af" > "$W/aferr"
  while read -r l; do problema "afirmatii.tsv: $l"; greseli=1; done < "$W/aferr"
fi
cut -f1 "$W/af" | LC_ALL=C sort -u > "$W/afid"
cut -f1 "$W/afuz" | LC_ALL=C sort -u > "$W/afuzid"

# pas161: subiectul fiecarei afirmatii e declarat in afirmatii-subiecte.tsv — un rand pe
# afirmatie, subiecte doar din registrul unic subiecte.tsv
AFS="$SCRIPT_DIR/afirmatii-subiecte.tsv"
if [ ! -f "$AFS" ] || [ ! -f "$SCRIPT_DIR/subiecte.tsv" ]; then
  problema "lipseste scripts/afirmatii-subiecte.tsv sau scripts/subiecte.tsv — subiectul afirmatiilor nu poate fi verificat"
else
  awk -F'\t' '
    FILENAME == ARGV[1] { if (!/^#/ && NF) s[$1] = 1; next }
    FILENAME == ARGV[2] { a[$1] = 1; next }
    /^#/ || /^[ \t]*$/ { next }
    NF != 4 { print "rand " FNR ": " NF " coloane in loc de 4"; next }
    { for (i = 1; i <= 4; i++) if ($i ~ /^[ ]*$/) { print $1 ": coloana " i " goala (se scrie \"-\")"; next } }
    !($1 in a) { print $1 ": nu e in afirmatii.tsv"; next }
    v[$1]++ { print $1 ": de doua ori"; next }
    { n++
      if (!($2 in s)) print $1 ": subiect principal necunoscut „" $2 "” (nu e in subiecte.tsv)"
      if ($3 != "-") { k = split($3, b, " ")
        for (i = 1; i <= k; i++) {
          if (!(b[i] in s)) print $1 ": subiect secundar necunoscut „" b[i] "”"
          else if (b[i] == $2) print $1 ": „" b[i] "” e si principal, si secundar"
          if (u[$1 SUBSEP b[i]]++) print $1 ": secundarul „" b[i] "” de doua ori" } }
      if ($4 == "aprobat") ap++
      else if ($4 != "propus") print $1 ": cum „" $4 "” — trebuie aprobat sau propus" }
    END { for (i in a) if (!(i in v)) print i ": afirmatie fara subiect declarat in afirmatii-subiecte.tsv"
          print "TOTAL " n + 0 " " ap + 0 }' "$SCRIPT_DIR/subiecte.tsv" "$W/af" "$AFS" > "$W/afs"
  grep -v '^TOTAL ' "$W/afs" | LC_ALL=C sort > "$W/afse"
  while IFS= read -r l; do problema "afirmatii-subiecte.tsv: $l"; greseli=1; done < "$W/afse"
  afs_n=$(awk '$1 == "TOTAL" { print $2 }' "$W/afs"); afs_a=$(awk '$1 == "TOTAL" { print $3 }' "$W/afs")
  if [ ! -s "$W/afse" ]; then
    if [ "${afs_n:-0}" -eq 0 ]; then problema "afirmatii-subiecte.tsv: nicio afirmatie citita — registrul e gol sau citirea s-a stricat"
    else ok "afirmatii-subiecte.tsv: $afs_n afirmatii, fiecare cu subiectul declarat ($afs_a aprobate, $((afs_n - afs_a)) propuse)"; fi
  fi
fi

# marcajul se pune doar pe <span>: altfel detectorul nu-l poate ocoli corect
awk -F'\t' '$3 != "span" {print $2 ": data-afirmatie=\"" $1 "\" pe <" $3 "> — se pune doar pe <span>"}' "$W/afuz" > "$W/x13"
while read -r l; do problema "$l"; greseli=1; done < "$W/x13"

# id marcat in pagina, dar absent din registru
while read -r i; do
  grep -qxF -- "$i" "$W/afid" && continue
  problema "data-afirmatie=\"$i\" nu exista in afirmatii.tsv — in: $(awk -F'\t' -v i="$i" '$1==i {print $2}' "$W/afuz" | sort -u | tr '\n' ' ')"
  greseli=1
done < "$W/afuzid"

# rand in registru, dar nemarcat nicaieri: afirmatia a disparut sau marcajul s-a pierdut
while read -r i; do
  grep -qxF -- "$i" "$W/afuzid" && continue
  problema "afirmatii.tsv: \"$i\" nu e marcat in nicio pagina publica — marcheaza-l sau sterge randul"
  greseli=1
done < "$W/afid"

# perechile: ce e marcat in RO e marcat si in NO, cu acelasi id
: > "$W/afpar"
while IFS="$TAB" read -r id col repo cro cno tro tno; do
  awk -F'\t' -v r="$repo/$cro" '$2==r {print $1}' "$W/afuz" | LC_ALL=C sort -u > "$W/afro"
  awk -F'\t' -v r="$repo/$cno" '$2==r {print $1}' "$W/afuz" | LC_ALL=C sort -u > "$W/afno"
  # diferenta de multimi cu awk (fara comm; corect si cand un fisier e gol)
  awk -v A="$W/afno" 'BEGIN {while ((getline l < A) > 0) a[l] = 1} !($0 in a)' "$W/afro" \
    | sed "s|^|$id: \"|; s|\$|\" marcat in RO, lipseste in NO ($repo/$cno)|" >> "$W/afpar"
  # pas260: o caseta scrisa voit doar in NO („Norsk perspektiv”): nota din afirmatii.tsv o spune („doar in NO, voit”)
  awk -v A="$W/afro" -v V="$SCRIPT_DIR/afirmatii.tsv" 'BEGIN {while ((getline l < A) > 0) a[l] = 1
      while ((getline l < V) > 0) {split(l, c, "\t"); if (c[7] ~ /doar in NO, voit/) a[c[1]] = 1}} !($0 in a)' "$W/afno" \
    | sed "s|^|$id: \"|; s|\$|\" marcat in NO, lipseste in RO ($repo/$cro)|" >> "$W/afpar"
done < "$W/m"
while read -r l; do problema "$l"; greseli=1; done < "$W/afpar"

# Amprentele (pas54): textul unei afirmatii verificate e inghetat.  Pentru fiecare
# marcaj, pe fiecare pagina publica: cksum pe textul dintre <span data-afirmatie>
# si </span>, fara tag-uri, cu spatiile unificate.  scripts/amprente.tsv tine
# perechile (id, fisier) cu amprenta lor.  Blocheaza:
#   - textul s-a schimbat dupa verificare        -> reverifica la sursa, apoi --amprente
#   - marcaj nou sau mutat (id refolosit in alt document) -> idem
#   - amprenta fara marcaj (marcajul a disparut)  -> idem
# Un id e astfel legat de documentele lui: nu poate acoperi alt text, altundeva.
# Din pas197, marcajul il gaseste cititorul comun, scripts/marcaje.awk (forma exacta, in
# afara comentariilor HTML).  Textul pentru amprenta: pana la </span>-ul pereche; cu un
# <span> inauntru, pana la primul </span>, ca inainte (si semnalat — pas90).
cat > "$W/ampr.awk" <<'AWK'
BEGIN { RS = "\001" }
{
  s = $0; marcaje(s)
  for (k = 1; k <= MK_N; k++) {
    id = MK_ID[k]
    if (MK_IMB[k]) {
      r = substr(s, MK_B[k]); j = index(r, "</span>"); if (j == 0) continue
      t = substr(r, 1, j - 1); print "!SPAN\t" id
    } else if (MK_E[k]) t = substr(s, MK_B[k], MK_E[k] - MK_B[k])
    else continue
    gsub(/<[^>]*>/, " ", t); gsub(/&nbsp;/, " ", t); gsub(/[ \t\r\n]+/, " ", t)
    sub(/^ /, "", t); sub(/ $/, "", t)
    print id "\t" t
  }
}
AWK
: > "$W/amprn"; : > "$W/ampspan"; : > "$W/amptxt"
while read -r f; do
  rel=${f#"$RADACINA"/}
  LC_ALL=C awk -f "$SCRIPT_DIR/marcaje.awk" -f "$W/ampr.awk" "$f" | while IFS="$TAB" read -r id txt; do
    if [ "$id" = '!SPAN' ]; then printf '%s\t%s\n' "$txt" "$rel" >> "$W/ampspan"; continue; fi
    printf '%s\t%s\t%s\n' "$id" "$rel" "$txt" >> "$W/amptxt"
    printf '%s\t%s\t%s\n' "$id" "$rel" "$(printf '%s' "$txt" | cksum | awk '{print $1 "-" $2}')"
  done >> "$W/amprn"
done < "$W/pub13"
LC_ALL=C sort "$W/amprn" > "$W/amprs"
# pas90: fiecare marcaj vazut in tag-uri trebuie sa aiba amprenta.  Amprenta se ia doar din
# forma exacta <span data-afirmatie="id">; altfel (alt atribut inainte, alte ghilimele)
# marcajul exista, dar textul lui nu era inghetat de nimic.  Se numara pe (id, fisier).
awk -F'\t' -v A="$W/amprs" '
  BEGIN { while ((getline l < A) > 0) { split(l, x, "\t"); na[x[1] "\t" x[2]]++ } }
  $3 == "span" { nt[$1 "\t" $2]++ }
  END { for (k in nt) if (nt[k] != na[k] + 0) { split(k, x, "\t")
          print "\"" x[1] "\" in " x[2] ": " nt[k] " marcaj(e), " na[k] + 0 " cu amprenta — marcajul se scrie exact <span data-afirmatie=\"" x[1] "\">, fara alt atribut inainte" } }
' "$W/afuz" > "$W/ampforma"

if [ "$MOD" = amprente ]; then
  # pas94: --amprente re-ingheata doar afirmatiile reverificate.  Regula de lucru:
  # „amprenta si dovada vin in acelasi patch” — deci o amprenta schimbata (sau noua) se
  # scrie doar daca randul afirmatiei din afirmatii.tsv sau un rand al ei din surse.tsv
  # s-a schimbat fata de ultimul commit.  Altfel amprenta veche ramane, iar garda blocheaza
  # mai departe.  Fiecare schimbare e spusa pe nume.
  : > "$W/ampold"; [ -f "$AMPRENTE" ] && grep -v '^#' "$AMPRENTE" | grep -v '^[[:space:]]*$' > "$W/ampold"
  : > "$W/afhead"; : > "$W/srhead"
  git -C "$HUB" show HEAD:scripts/afirmatii.tsv 2>/dev/null | grep -v '^#' | grep -v '^[[:space:]]*$' > "$W/afhead"
  git -C "$HUB" show HEAD:scripts/surse.tsv 2>/dev/null | grep -v '^#' | grep -v '^[[:space:]]*$' > "$W/srhead"
  : > "$W/srnow"; [ -f "$SCRIPT_DIR/surse.tsv" ] && grep -v '^#' "$SCRIPT_DIR/surse.tsv" | grep -v '^[[:space:]]*$' > "$W/srnow"
  awk -F'\t' -v AH="$W/afhead" -v AN="$W/af" -v SH="$W/srhead" -v SN="$W/srnow" -v OLD="$W/ampold" -v RAP="$W/amprap" '
    function citeste(f, arr,   l, x) { while ((getline l < f) > 0) { split(l, x, "\t"); arr[x[1]] = arr[x[1]] "\n" l } close(f) }
    BEGIN { OFS = "\t"; citeste(AH, ah); citeste(AN, an); citeste(SH, sh); citeste(SN, sn)
            while ((getline l < OLD) > 0) { split(l, x, "\t"); v[x[1] "\t" x[2]] = x[3] } }
    { k = $1 "\t" $2; vazut[k] = 1; atins = (ah[$1] != an[$1]) || (sh[$1] != sn[$1])
      if ((k in v) && v[k] == $3) { print; next }
      if (atins) { print; print ((k in v) ? "SCHIMBAT" : "NOU") "\t\"" $1 "\" in " $2 > RAP; next }
      print "REFUZ\t\"" $1 "\" in " $2 ": " ((k in v) ? "textul s-a schimbat" : "marcaj nou sau mutat") ", dar randul lui din afirmatii.tsv si sursele lui din surse.tsv sunt neschimbate — dupa reverificarea la sursa actualizeaza dovada, apoi --amprente" > RAP
      if (k in v) print $1, $2, v[k] }
    END { for (k in v) if (!(k in vazut)) { split(k, x, "\t"); print "SCOS\t\"" x[1] "\" in " x[2] > RAP } }
  ' "$W/amprs" | LC_ALL=C sort > "$W/amprnou"
  {
    echo "# amprente.tsv — amprentele afirmatiilor verificate (verifica-site.sh [13], din pas54)."
    echo "# Un rand = un marcaj <span data-afirmatie> pe o pagina publica:  id TAB fisier TAB cksum"
    echo "# cksum: suma si lungimea textului din marcaj, fara tag-uri, cu spatiile unificate."
    echo "# NU se editeaza de mana.  Dupa ce o afirmatie a fost (re)verificata la sursa:"
    echo "#   sh ~/norgedan.github.io/scripts/verifica-site.sh --amprente"
    echo "# si diferenta (git diff scripts/amprente.tsv) se citeste inainte de commit."
    cat "$W/amprnou"
  } > "$AMPRENTE"
  echo ""
  [ -f "$W/amprap" ] && LC_ALL=C sort "$W/amprap" | while IFS="$TAB" read -r k m; do
    case "$k" in NOU) echo "  nou:          $m" ;; SCHIMBAT) echo "  re-inghetat:  $m" ;; SCOS) echo "  scos:         $m" ;; REFUZ) echo "  REFUZAT:      $m" ;; esac
  done
  echo "  amprente.tsv rescris: $(wc -l < "$W/amprnou" | tr -d ' ') marcaje.  Citeste diferenta inainte de commit:"
  echo "    git -C $HUB diff scripts/amprente.tsv"
  echo ""
  if [ -f "$W/amprap" ] && grep -q '^REFUZ' "$W/amprap"; then exit 1; fi
  exit 0
fi

while IFS= read -r l; do problema "$l"; greseli=1; done < "$W/ampforma"
[ -f "$W/ampspan" ] && while IFS="$TAB" read -r i r; do
  problema "\"$i\" in $r: <span> in interiorul marcajului — amprenta s-ar opri la primul </span>; scoate span-ul interior"; greseli=1
done < "$W/ampspan"
if [ ! -f "$AMPRENTE" ]; then
  problema "lipseste scripts/amprente.tsv — dupa verificarea afirmatiilor: sh $0 --amprente"; greseli=1
else
  grep -v '^#' "$AMPRENTE" | grep -v '^[[:space:]]*$' | LC_ALL=C sort > "$W/ampro"
  # aceeasi pereche (id, fisier): amprenta schimbata = text schimbat
  awk -F'\t' -v A="$W/ampro" '
    BEGIN { while ((getline l < A) > 0) { split(l, x, "\t"); v[x[1] "\t" x[2]] = x[3] } }
    { k = $1 "\t" $2; vazut[k] = 1
      if (!(k in v)) print "marcaj fara amprenta: \"" $1 "\" in " $2 " — afirmatie noua sau mutata (un id e legat de documentele lui); dupa verificarea la sursa: --amprente"
      else if (v[k] != $3) print "\"" $1 "\" in " $2 ": textul afirmatiei s-a schimbat dupa verificare — reverifica la sursa, apoi --amprente" }
    END { for (k in v) if (!(k in vazut)) { split(k, x, "\t"); print "amprenta fara marcaj: \"" x[1] "\" in " x[2] " — marcajul a disparut; dupa verificare: --amprente" } }
  ' "$W/amprs" | LC_ALL=C sort > "$W/amprerr"
  while IFS= read -r l; do problema "$l"; greseli=1; done < "$W/amprerr"
fi

# pas94: aceeasi afirmatie, aceleasi cifre in RO si in NO.  O afirmatie verificata a carei
# traducere are alta cifra (999 in loc de 124, un „trilion” cu alt sens) nu are voie sa treaca:
# amprenta ar ingheta fiecare limba separat, cu greseala cu tot.  Cifrele se compara ca
# multimi, dupa normalizare: separatorul de mii (punct sau spatiu, si cel neseparabil)
# scos, virgula zecimala = punct.  Diferentele doar de forma (un numar scris in litere,
# 13:51 fata de 13.51) se accepta in scripts/cifre-ok.txt:  id TAB motiv.
CIFRE_OK="$SCRIPT_DIR/cifre-ok.txt"
: > "$W/cifok"; [ -f "$CIFRE_OK" ] && grep -v '^#' "$CIFRE_OK" | grep -v '^[[:space:]]*$' > "$W/cifok"
LC_ALL=C awk -F'\t' -v MF="$W/m" -v OK="$W/cifok" -v AFI="$W/afid" "$LIB_AWK"'
  function cifre(t, arr,   m) { t = normcifre(t)
    while (match(t, /[0-9]+([.,][0-9]+)?/)) { m = substr(t, RSTART, RLENGTH); gsub(/,/, ".", m); arr[m] = 1; t = substr(t, RSTART + RLENGTH) } }
  BEGIN { while ((getline l < MF) > 0) { split(l, x, "\t"); lb[x[3] "/" x[4]] = "ro"; dc[x[3] "/" x[4]] = x[1]; lb[x[3] "/" x[5]] = "no"; dc[x[3] "/" x[5]] = x[1] }
          while ((getline l < OK) > 0) { split(l, x, "\t"); acc[x[1]] = 1 }
          while ((getline l < AFI) > 0) reg[l] = 1 }
  !($2 in lb) { next }
  { k = dc[$2] SUBSEP $1; ids[k] = 1; delete tmp; cifre($3, tmp)
    for (c in tmp) if (lb[$2] == "ro") ro[k, c] = 1; else no[k, c] = 1 }
  END {
    for (k in ids) { split(k, x, SUBSEP); dr = ""; dn = ""
      for (q in ro) { split(q, y, SUBSEP); if (y[1] SUBSEP y[2] == k && !((k, y[3]) in no)) dr = dr " " y[3] }
      for (q in no) { split(q, y, SUBSEP); if (y[1] SUBSEP y[2] == k && !((k, y[3]) in ro)) dn = dn " " y[3] }
      if (dr == "" && dn == "") { if (x[2] in acc) inutil[x[2]] = 1; continue }
      dif[x[2]] = 1
      if (x[2] in acc) continue
      print "P\t\"" x[2] "\" (" x[1] "): cifre diferite intre RO si NO — doar in RO:" (dr == "" ? " -" : dr) "; doar in NO:" (dn == "" ? " -" : dn) " — reverifica traducerea; daca e doar forma, accepta in cifre-ok.txt cu motivul" }
    for (i in acc) { if (!(i in reg)) print "P\tcifre-ok.txt: \"" i "\" nu e in afirmatii.tsv — scoate-l"
      else if ((i in inutil) && !(i in dif)) print "A\tcifre-ok.txt: \"" i "\" are acum aceleasi cifre in RO si NO — acceptarea nu mai trebuie, scoate-o" } }
' "$W/amptxt" | LC_ALL=C sort > "$W/cifrerr"
while IFS="$TAB" read -r k l; do
  case "$k" in P) problema "$l"; greseli=1 ;; A) atentie "$l" ;; esac
done < "$W/cifrerr"

if [ "$greseli" -eq 0 ]; then
  n=$(wc -l < "$W/af" | tr -d ' ')
  if [ "$n" -eq 0 ]; then ok "registrul e gol — nicio afirmatie marcata inca"
  else ok "$n afirmatii in registru, toate marcate, perechile RO-NO intregi; $(wc -l < "$W/amprs" | tr -d ' ') marcaje cu amprenta neschimbata"; fi
fi

# datoria de verificare: vizibila la fiecare rulare, fara sa blocheze lucrul
nv=$(awk -F'\t' '$3=="de-verificat"' "$W/af" | wc -l | tr -d ' ')
nc=$(awk -F'\t' '$3=="de-corectat"' "$W/af" | wc -l | tr -d ' ')
if [ "$nv" -gt 0 ] || [ "$nc" -gt 0 ]; then
  atentie "datoria de verificare: $nv de verificat, $nc de corectat"
  awk -F'\t' '$3=="de-corectat" || $3=="de-verificat" {print "             " $3 ": " $1}' "$W/af"
fi

# faptele care se invechesc: data de reverificare a trecut
AZI=$(date +%Y-%m-%d)
awk -F'\t' -v azi="$AZI" '$8 != "-" && $8 <= azi {print $1 " (pana la " $8 ")"}' "$W/af" > "$W/afexp"
if [ -s "$W/afexp" ]; then
  atentie "$(wc -l < "$W/afexp" | tr -d ' ') afirmatii au trecut de data de reverificare — de confruntat din nou cu sursa:"
  sed 's|^|             |' "$W/afexp"
fi
nper=$(awk -F'\t' '$8 != "-"' "$W/af" | wc -l | tr -d ' ')
[ -s "$W/afexp" ] || ok "$nper afirmatii cu termen de reverificare, niciunul depasit"

# detectorul de certitudine: textul public NEMARCAT care suna a dovada
cat > "$W/cert.awk" <<'AWK'
# Ruleaza cu LC_ALL=C: tolower atinge doar literele ASCII, identic pe orice
# implementare; literele cu diacritice se compara exact, octet cu octet.
# Potrivire pe cuvinte intregi: inainte si dupa tipar nu sta o litera
# ("overbeviser" nu e "beviser").  Octetii peste ~ (diacriticele) conteaza ca
# litere; cratima e granita, deci "s-a dovedit" si "a demonstrat-o" se prind.
BEGIN {
  while ((getline l < TF) > 0) { np++; p[np] = l; pl[np] = tolower(l) }
  # din pas55, un fragment acceptat poate fi legat de fisierul unde a fost citit:
  #   cale/fisier.html TAB fragment     (fara TAB: acceptat pe tot site-ul, ca pana acum)
  while ((getline l < OKF) > 0) { nk++; t = index(l, "\t"); if (t > 0) { kf[nk] = substr(l, 1, t - 1); k[nk] = substr(l, t + 1) } else { kf[nk] = ""; k[nk] = l } }
  RS = "\001"      # dupa citirea listelor: pagina intreaga, intr-un singur sir
}
# afirmatiile marcate sunt deja in registru: din pas199 le scoate cititorul comun
# (marcaje.awk, fara_marcaje), pe pagina intreaga, cu numerele de rand pastrate; aici
# raman tag-urile, cratima discreta, spatiile unificate
function curat(s) {
  gsub(/<[^>]*>/, " ", s); gsub(/\302\255/, "", s); gsub(/[ \t\r]+/, " ", s)
  sub(/^ /, "", s); sub(/ $/, "", s)
  return s
}
{ PAG = $0 }
# pas91: fiecare rand se citeste impreuna cu inceputul randului urmator, ca o expresie
# rupta pe doua randuri („a” / „demonstrat”) sa fie prinsa; se raporteaza doar ce incepe
# pe randul curent, deci nimic de doua ori.  Granita: \001, pe care niciun fragment nu-l are.
END {
  PAG = fara_marcaje(PAG); N = split(PAG, L, "\n"); if (N > 0 && L[N] == "" && substr(PAG, length(PAG)) == "\n") N--
  for (n = 1; n <= N; n++) {
    cs = curat(L[n]); if (cs == "") continue
    # pas200: din randul urmator, primele 80 de caractere, fara un tag ramas taiat la capat
    cn = ""; if (n < N) { cn = substr(L[n + 1], 1, 80); sub(/<[^>]*$/, "", cn); cn = curat(cn) }
    s = cs "\001" cn
    # fragmentele citite si acceptate
    for (q = 1; q <= nk; q++) { if (kf[q] != "" && kf[q] != R) continue; while ((i = index(s, k[q])) > 0) s = substr(s, 1, i - 1) " " substr(s, i + length(k[q])) }
    b = index(s, "\001"); gsub(/\001/, " ", s)
    ls = tolower(s); gasit = ""; prim = 0
    for (q = 1; q <= np; q++) if ((i = cuvant(ls, pl[q])) > 0 && i < b) {
      gasit = gasit (gasit == "" ? "" : ", ") p[q]
      if (prim == 0) prim = i
    }
    if (gasit == "") continue
    a = prim - 50; if (a < 1) a = 1
    f = substr(s, a, 130)
    if (a > 1) sub(/^[^ ]* /, "", f)
    if (a + 130 <= length(s)) sub(/ [^ ]*$/, "", f)
    sub(/^ +/, "", f); sub(/ +$/, "", f)
    print R ":" n "\t" gasit "\t" f
  }
}
AWK
if [ ! -f "$CERT" ]; then
  atentie "lipseste scripts/certitudini.txt — detectorul de certitudine nu ruleaza"
else
  grep -v '^#' "$CERT" | grep -v '^[[:space:]]*$' > "$W/cert"
  : > "$W/certok"
  [ -f "$CERT_OK" ] && grep -v '^#' "$CERT_OK" | grep -v '^[[:space:]]*$' > "$W/certok"
  : > "$W/certhit"
  while read -r f; do
    LC_ALL=C awk -v R="${f#"$RADACINA"/}" -v TF="$W/cert" -v OKF="$W/certok" -f "$SCRIPT_DIR/lib.awk" -f "$SCRIPT_DIR/marcaje.awk" -f "$W/cert.awk" "$f" >> "$W/certhit"
  done < "$W/pub13"
  if [ -s "$W/certhit" ]; then
    atentie "$(wc -l < "$W/certhit" | tr -d ' ') locuri cu cuvinte de certitudine in text nemarcat — de citit:"
    awk -F'\t' '{print "             " $1 "  [" $2 "]"; print "               ... " $3 " ..."}' "$W/certhit"
  else
    ok "niciun cuvant de certitudine in textul nemarcat ($(wc -l < "$W/cert" | tr -d ' ') tipare)"
  fi
fi

# pas130: dovezile la vedere.  dovezi.html arata cititorului, pentru fiecare afirmatie
# marcata, eticheta si sursele (adresa, data, cine a citit-o).  E generata din registre;
# garda o regenereaza si o compara — o pagina ramasa in urma opreste push-ul.
if [ ! -f "$SCRIPT_DIR/dovezi.sh" ]; then
  problema "[13] scripts/dovezi.sh lipseste — pagina dovezilor nu poate fi verificata"
elif ! RADACINA="$RADACINA" sh "$SCRIPT_DIR/dovezi.sh" > "$W/dovezi.gen" 2> "$W/dovezi.err"; then
  problema "[13] scripts/dovezi.sh s-a oprit cu eroare: $(head -1 "$W/dovezi.err")"
elif [ ! -f "$HUB/dovezi.html" ]; then
  problema "[13] dovezi.html lipseste din hub — sh scripts/dovezi.sh --scrie"
elif ! cmp -s "$W/dovezi.gen" "$HUB/dovezi.html"; then
  problema "[13] dovezi.html nu e la zi cu registrele (sau a fost schimbata de mana) — sh scripts/dovezi.sh --scrie"
else
  ok "dovezi.html la zi: $(grep -c '<section class="af"' "$HUB/dovezi.html") afirmatii cu eticheta si sursele lor, la vedere"
fi
# pas154: faptul scris o singura data (pasul 2 al remodelarii).  scripts/texte.tsv tine
# textul afirmatiilor inscrise, in cel mult doua forme; scripts/texte.sh compara paginile
# cu el.  Un text schimbat direct in pagina, o pagina care poarta marcajul fara sa fie in
# registru sau un registru stricat opresc push-ul.  Un singur cod: garda citeste iesirea
# lui texte.sh, nu reface comparatia.  Indreptarea: sh scripts/texte.sh [--scrie].
if [ ! -f "$SCRIPT_DIR/texte.sh" ] || [ ! -f "$SCRIPT_DIR/texte.tsv" ]; then
  problema "[13] scripts/texte.sh sau scripts/texte.tsv lipseste — textele inscrise nu pot fi verificate"
else
  RADACINA="$RADACINA" sh "$SCRIPT_DIR/texte.sh" > "$W/texte13" 2>&1; tx=$?
  txn=$(sed -n 's/^  texte\.tsv: \([0-9][0-9]*\) afirmatii inscrise; \([0-9][0-9]*\) locuri la fel.*/\1 \2/p' "$W/texte13")
  if [ "$tx" -gt 1 ]; then
    problema "[13] texte.sh s-a oprit cu eroare (cod $tx): $(grep -v '^ *$' "$W/texte13" | tail -1)"
  elif [ "$tx" -eq 1 ]; then
    grep -E '^  (ALTFEL|PROBLEMA) |^PROBLEMA ' "$W/texte13" > "$W/texte13p"
    [ -s "$W/texte13p" ] || echo "  PROBLEMA texte.sh a iesit cu 1 fara sa spuna de ce" > "$W/texte13p"
    while read -r fel rest; do problema "[13] texte.tsv: $fel $(echo "$rest" | sed 's/  */ /g') — sh scripts/texte.sh"; done < "$W/texte13p"
  elif [ -z "$txn" ] || [ "${txn%% *}" -eq 0 ] || [ "${txn##* }" -eq 0 ]; then
    # santinela: iesire 0, dar nimic numarat — registru gol sau iesire care nu mai poate fi citita
    problema "[13] texte.sh nu a numarat nicio afirmatie inscrisa sau niciun loc (santinela) — registrul e gol ori iesirea lui nu mai poate fi citita"
  else
    ok "texte.tsv: ${txn%% *} afirmatii inscrise, scrise o singura data; ${txn##* } locuri din pagini au textul din registru"
  fi
fi
# pas130: fiecare marcaj are, imediat dupa el, semnul de dovada spre propria afirmatie,
# iar fiecare semn sta dupa un marcaj cu acelasi id.  Citit din textul brut (marcajele
# pot fi imbricate: semnul vine dupa inchiderea lor).
cat > "$W/dov.awk" <<'AWK'
BEGIN { RS = "\001" }
{
  # pas197: marcajele si </span>-ul lor pereche, din scripts/marcaje.awk
  marcaje($0); nm = 0
  for (k = 1; k <= MK_N; k++) {
    id = MK_ID[k]
    if (!MK_E[k]) { print R "\t" id "\tmarcaj neinchis"; break }
    nm++
    w = "<a class=\"nd-dov\" href=\"https://norgedan.github.io/dovezi.html#" id "\""
    if (substr($0, MK_E[k] + 7, length(w)) != w) print R "\t" id "\tfara semnul de dovada imediat dupa marcaj (sau semnul trimite spre alt id)"
  }
  # semnele se numara, ca inainte, pe textul fara comentarii
  s = $0
  while ((i = index(s, "<!--")) > 0) { j = index(substr(s, i), "-->"); if (j == 0) { s = substr(s, 1, i - 1); break }; s = substr(s, 1, i - 1) substr(s, i + j + 2) }
  ns = 0; t = s
  while ((i = index(t, "<a class=\"nd-dov\"")) > 0) { ns++; t = substr(t, i + 1) }
  if (ns != nm) print R "\t-\t" ns " semne de dovada, " nm " marcaje — un semn fara marcaj"
}
AWK
: > "$W/dovp"
while read -r f; do LC_ALL=C awk -v R="${f#"$RADACINA"/}" -f "$SCRIPT_DIR/marcaje.awk" -f "$W/dov.awk" "$f" >> "$W/dovp"; done < "$W/pub13"
if [ -s "$W/dovp" ]; then
  while IFS="$TAB" read -r r id m; do problema "[13] $r: $id — $m"; done < "$W/dovp"
else
  ok "fiecare marcaj din pagini are semnul de dovada ↗ spre dovezi.html#id"
fi

# pas128: regula „Știința și Creatorul” (pas126, aprobată de Bogdan). Metoda științifică
# nu-L pune pe Dumnezeu ca ipoteză; trecerea la „știința dovedește/infirmă pe Dumnezeu”
# e un pas filozofic. O propoziție din textul public NEMARCAT care leagă știința, pe
# Dumnezeu și un verb de dovadă, fără etichetă („credem”, „interpretare”; NO „vi tror”,
# „tolkning”), se semnalează — de citit, nu blochează. Măsurat la scriere: zero locuri.
cat > "$W/stiinta.awk" <<'AWK'
# stiinta.awk (pas128) — regula „Știința și Creatorul”: o propoziție din textul public
# NEMARCAT care spune că știința dovedește/infirmă pe Dumnezeu, fără etichetă
# („credem”, „interpretare”; NO: „vi tror”, „tolkning”) — de citit.
# LC_ALL=C: tolower doar pe ASCII; diacriticele se compara exact, octet cu octet.
function oricare(t, lista,   n, a, q) { n = split(lista, a, "|"); for (q = 1; q <= n; q++) if (cuvant(t, a[q])) return 1; return 0 }
# pas199: marcajele le scoate cititorul comun (marcaje.awk, fara_marcaje), pe pagina intreaga
function curat(s) {
  gsub(/<[^>]*>/, " ", s); gsub(/\302\255/, "", s); gsub(/&nbsp;/, " ", s); gsub(/[ \t\r]+/, " ", s)
  return s
}
BEGIN {
  RS = "\001"
  STI = "Știința|Știință|Științei|Științific|Științifică|știința|știință|științei|stiinta|stiintei|științific|științifică|stiintific|stiintifica|vitenskap|vitenskapen|vitenskapelig|vitenskapelige|science"
  DZ  = "dumnezeu|dumnezeul|dumnezeului|creator|creatorul|creatorului|gud|guds|skaper|skaperen"
  VB  = "dovedește|dovedeste|dovedesc|demonstrează|demonstreaza|infirmă|infirma|infirmat|dovedit|demonstrat|nu există|nu exista|beviser|bevist|bevise|motbeviser|motbevist|finnes ikke|ikke finnes"
  ET  = "credem|interpretare|credință|credinta|vi tror|tolkning|tro"
}
{ PAG = $0 }
END {
  PAG = fara_marcaje(PAG); N = split(PAG, L, "\n"); if (N > 0 && L[N] == "" && substr(PAG, length(PAG)) == "\n") N--
  T = ""; for (r = 1; r <= N; r++) T = T " " curat(L[r])
  n = split(T, P, /[.!?] /)
  for (i = 1; i <= n; i++) {
    s = P[i]; ls = tolower(s)
    if (oricare(ls, STI) && oricare(ls, DZ) && oricare(ls, VB) && !oricare(ls, ET)) {
      sub(/^ +/, "", s); if (length(s) > 160) s = substr(s, 1, 157) "..."
      print R "\t" s
    }
  }
}
AWK
: > "$W/stihit"
while read -r f; do
  LC_ALL=C awk -v R="${f#"$RADACINA"/}" -f "$SCRIPT_DIR/lib.awk" -f "$SCRIPT_DIR/marcaje.awk" -f "$W/stiinta.awk" "$f" >> "$W/stihit"
done < "$W/pub13"
if [ -s "$W/stihit" ]; then
  atentie "$(wc -l < "$W/stihit" | tr -d ' ') propoziții spun, fără etichetă, că știința dovedește sau infirmă pe Dumnezeu — regula „Știința și Creatorul”: INTERPRETARE sau „credem”:"
  awk -F'\t' '{print "             " $1; print "               ... " $2 " ..."}' "$W/stihit"
else
  ok "nicio propoziție fără etichetă despre știință care ar dovedi sau infirma pe Dumnezeu (regula „Știința și Creatorul”)"
fi

# ════════════════════════════════════════════════════════════════════
titlu 14 "Citatele biblice == textul editiilor declarate (1688 RO, 1930 NO)"
# ════════════════════════════════════════════════════════════════════
# Fiecare <blockquote class="verse"> (si "hero-verse") din documente se confrunta
# cu editia declarata a limbii lui: RO — Biblia de la Bucuresti (1688),
# NO — Bibelen 1930 (Det Norske Bibelselskap).  Textele stau DOAR local,
# langa clone, in afara oricarui repo:
#     RADACINA/biblii/b1688.txt          RADACINA/biblii/Norsk-1930.json
# (alta cale: variabila NORGEDAN_BIBLII).
# Lipsa unui text NU mai trece in tacere (pas53):
#   push   — text lipsa sau cu alta amprenta = PROBLEMA; ocolire doar constienta,
#            vizibila in raport:  NORGEDAN_FARA_BIBLII=1 git push
#   manual — ATENTIE (esti in mijlocul lucrului)
#   ci     — NO se confrunta (verifica.yml aduce Bibelen 1930, commit fixat);
#            RO 1688 sta doar local, deci in CI se sare, declarat.
# Santinela: un text prezent din care nu iese niciun citat confruntat = PROBLEMA
# (extragerea s-a stricat; pe acest site sunt sute de citate).
# Confruntarea: aceleasi cuvinte, in aceeasi ordine; ghilimelele, apostroful,
# punctuatia si majusculele nu decid.  Taieturile marcate cu „…” sunt permise:
# fiecare bucata trebuie sa existe in verset, in ordine.
# Nu acopera (inca): citatele din proza, intre ghilimele, cu trimitere in paranteza.

BIBLII="${NORGEDAN_BIBLII:-$RADACINA/biblii}"
B1688="$BIBLII/b1688.txt"; B1930="$BIBLII/Norsk-1930.json"
# amprentele textelor confruntate (cksum): alt fisier = alte rezultate
CK1688="4063011430 5536761"; CK1930="428768866 8024090"

# textul de referinta lipsa sau schimbat: cat de grav, dupa mod
lipsa_text() {
  case "$MOD" in
    push|ci)
      if [ "$MOD" = push ] && [ "${NORGEDAN_FARA_BIBLII:-}" = 1 ]; then
        atentie "$1 — OCOLIRE CONSTIENTA (NORGEDAN_FARA_BIBLII=1): aceste citate nu sunt confruntate"
      else
        problema "$1 — citatele nu pot fi confruntate (ocolire doar constienta: NORGEDAN_FARA_BIBLII=1 git push)"
      fi ;;
    *) atentie "$1 — citatele nu sunt confruntate" ;;
  esac
}
ARE_RO=0; ARE_NO=0
if [ "$MOD" = ci ]; then
  echo "  (RO 1688 sarit in CI — textul sta doar local; NO 1930 se confrunta)"
elif [ -f "$B1688" ]; then ARE_RO=1
else lipsa_text "lipseste $B1688 (RO, Biblia 1688)"; fi
if [ -f "$B1930" ]; then ARE_NO=1
elif [ "$MOD" = ci ]; then problema "lipseste $B1930 in CI — pasul care il aduce din verifica.yml a esuat"
else lipsa_text "lipseste $B1930 (NO, Bibelen 1930)"; fi
if [ "$ARE_RO" = 1 ] && [ "$(cksum < "$B1688" | awk '{print $1, $2}')" != "$CK1688" ]; then
  lipsa_text "b1688.txt difera de textul cu care s-a lucrat (cksum)"; ARE_RO=0
fi
if [ "$ARE_NO" = 1 ] && [ "$(cksum < "$B1930" | awk '{print $1, $2}')" != "$CK1930" ]; then
  lipsa_text "Norsk-1930.json difera de textul cu care s-a lucrat (cksum)"; ARE_NO=0
fi
if [ "$ARE_RO" = 1 ] || [ "$ARE_NO" = 1 ]; then
  cat > "$W/idx1688.awk" <<'AWK'
# idx1688.awk — indexul Bibliei de la Bucuresti (1688): iesire  COD TAB cap TAB vers TAB text
BEGIN {
  n = split("FAC IES LEV NUM DEU IOS JDC RUT 1IMP 2IMP 3IMP 4IMP 1PAR 2PAR EZD NEE EST IOV " \
            "PAR ECL CANT ISA IER PLA IEZ DAN OSE IOI AMO AVD ION MIH NAU AVV SOF AGG ZAH MAL " \
            "TOV IUT VAR 3EZD INT SIR 1MAC 2MAC 3MAC 4MAC " \
            "MAT MAR LUC IOA FAP ROM 1COR 2COR GAL EFE FLP COL 1TES 2TES 1TIM 2TIM TIT FLM EVR " \
            "IAC 1PET 2PET 1IOA 2IOA 3IOA IUD APO", C, " ")
  k = 0; b = ""; cap = 0; v = 0
}
{ sub(/^[\f\r]+/, ""); sub(/\r$/, "") }
# trimiteri marginale lipite la sfarsitul versetului: "... zideaște. Fapt. Ap. 15, 20."
#   "... făcut. A 2 Leage 5, 14."   "... Enos. 5, 6."   "... 1, 26; 9, 6; Col. 3, 10."
# Se scot cuvant cu cuvant, de la coada: numere ("15," "20." "3-5;"), abrevieri scurte
# cu punct ("Fapt." "Ap." "Col.") si "A", "Leage".  Doar daca coada are o pereche "N, N".
function fara_trimiteri(t,   n, w, i, j, x) {
  if (t !~ /[0-9]+[,.] [0-9]+[-0-9,;.]*$/) return t
  n = split(t, w, " ")
  for (i = n; i > 0; i--) {
    x = w[i]
    if (x ~ /^[0-9]+(-[0-9]+)?[,;.]?$/) continue
    if (x == "A" || x == "Leage" || x == "Leage," ) continue
    if (x ~ /\.$/ && length(x) <= 9 && (x ~ /^[A-Z]/ || x ~ /^(Ă|Â|Î|Ș|Ț)/)) continue
    # nume intreg de carte ("Luca", "Neemia", "Sirah") urmat de un numar
    if (i < n && w[i + 1] ~ /^[0-9]/ && length(x) <= 9 && x ~ /^([A-Z]|Ă|Â|Î|Ș|Ț)[a-zăâîșț]*$/) continue
    break
  }
  if (i == n) return t
  x = ""; for (j = 1; j <= i; j++) x = x (j > 1 ? " " : "") w[j]
  return x
}
# o cheie apare o singura data: prima aparitie e versetul cartii (adaosurile vin dupa)
function flush(   key) {
  t = fara_trimiteri(t)
  key = b SUBSEP cap SUBSEP v; if (b != "" && v > 0 && !(key in vazut)) { vazut[key] = 1; print b "\t" cap "\t" v "\t" t }; v = 0; t = "" }
/^CAP 1$/ { flush(); k++; b = C[k]; cap = 1; next }
/^CAP [0-9]+$/ { flush(); cap = $2 + 0; next }
/^(CATHISMA [0-9]+\. )?PSALMUL [0-9]+$/ { flush(); b = "PSA"; cap = $NF + 0; next }
# dupa Apocalipsa urmeaza tabelele liturgice: indexul se opreste
b == "APO" && /^APOSTOLUL / { flush(); b = ""; stop = 1 }
stop { next }
# trimiteri marginale:  "Ioan 1, 1, 2; Evr. 1, 10."  "1 Paral. 2, 5."
/^([1-4] )?[A-ZĂÂÎȘȚ][^ ]* [0-9]+, [0-9]/ && /\.$/ { next }
{
  l = $0
  if (match(l, /^[0-9]+\.(\[[0-9]+\.[^]]*\])? */)) {
    flush(); num = substr(l, 1, RLENGTH); sub(/\..*/, "", num); v = num + 0
    t = substr(l, RLENGTH + 1); next
  }
  if (v > 0 && l != "") t = t " " l
}
END { flush(); if (k != 75) print "EROARE\t" k " carti, trebuie 75" > "/dev/stderr" }
AWK
  cat > "$W/idx1930.awk" <<'AWK'
# idx1930.awk — indexul Bibelen 1930 (JSON scrollmapper): iesire  COD TAB cap TAB vers TAB text
BEGIN {
  n = split("Genesis:FAC Exodus:IES Leviticus:LEV Numbers:NUM Deuteronomy:DEU Joshua:IOS Judges:JDC Ruth:RUT " \
    "I Samuel:1IMP II Samuel:2IMP I Kings:3IMP II Kings:4IMP I Chronicles:1PAR II Chronicles:2PAR Ezra:EZD " \
    "Nehemiah:NEE Esther:EST Job:IOV Psalms:PSA Proverbs:PAR Ecclesiastes:ECL Song of Solomon:CANT Isaiah:ISA " \
    "Jeremiah:IER Lamentations:PLA Ezekiel:IEZ Daniel:DAN Hosea:OSE Joel:IOI Amos:AMO Obadiah:AVD Jonah:ION " \
    "Micah:MIH Nahum:NAU Habakkuk:AVV Zephaniah:SOF Haggai:AGG Zechariah:ZAH Malachi:MAL Matthew:MAT Mark:MAR " \
    "Luke:LUC John:IOA Acts:FAP Romans:ROM I Corinthians:1COR II Corinthians:2COR Galatians:GAL Ephesians:EFE " \
    "Philippians:FLP Colossians:COL I Thessalonians:1TES II Thessalonians:2TES I Timothy:1TIM II Timothy:2TIM " \
    "Titus:TIT Philemon:FLM Hebrews:EVR James:IAC I Peter:1PET II Peter:2PET I John:1IOA II John:2IOA " \
    "III John:3IOA Jude:IUD Revelation of John:APO", P, " ")
  # numele cu spatii au fost taiate de split: le refacem
  s = ""; for (i = 1; i <= n; i++) { s = s (s == "" ? "" : " ") P[i]; if (s ~ /:/) { k = s; sub(/:.*/, "", k); v = s; sub(/^[^:]*:/, "", v); M[k] = v; s = "" } }
}
/"name": "/  { x = $0; sub(/^[^"]*"name": "/, "", x); sub(/",?[ \t]*$/, "", x); b = (x in M) ? M[x] : "?" x; next }
/"chapter": / { x = $0; gsub(/[^0-9]/, "", x); cap = x + 0; next }
/"verse": /   { x = $0; gsub(/[^0-9]/, "", x); v = x + 0; next }
/"text": "/   { x = $0; sub(/^[^"]*"text": "/, "", x); sub(/"[ \t]*,?[ \t]*$/, "", x); gsub(/\\"/, "\"", x); gsub(/\\\\/, "\\", x)
  # erata textului digital (scrollmapper, la fel pe biblehub): cuvinte dublate la digitizare
  if (b == "2TIM" && cap == 3 && v == 16) sub(/av Gud av Gud/, "av Gud", x)
  print b "\t" cap "\t" v "\t" x }
AWK
  cat > "$W/citate.awk" <<'AWK'
# citate.awk — confrunta blocurile <blockquote class="verse"> cu textul de referinta.
# Variabile: IDX (indexul: COD TAB cap TAB vers TAB text), LIMBA (ro|no), R (calea afisata).
# Iesire, cate o linie pe bloc:  STARE TAB R TAB referinta TAB detaliu
#   STARE = OK | GRESIT | NEGASIT | SARIT | NECUNOSCUT
function lower(s) {
  s = tolower(s)
  gsub(/Ă/, "ă", s); gsub(/Â/, "â", s); gsub(/Î/, "î", s); gsub(/Ș/, "ș", s); gsub(/Ț/, "ț", s)
  gsub(/Ş/, "ș", s); gsub(/Ţ/, "ț", s); gsub(/ş/, "ș", s); gsub(/ţ/, "ț", s)
  gsub(/Å/, "å", s); gsub(/Æ/, "æ", s); gsub(/Ø/, "ø", s); gsub(/É/, "é", s)
  return s
}
# blocul e citat biblic daca atributul class contine cuvantul "verse" sau
# "hero-verse" (pas54): <blockquote class="verse x"> sau class='verse' nu mai
# scapa nevazute, cum scapau cand se cauta sirul exact class="verse".
function e_verse(tag,   v, n, w, i) {
  if (match(tag, /class[ \t\r\n]*=[ \t\r\n]*"[^"]*"/) || match(tag, /class[ \t\r\n]*=[ \t\r\n]*'[^']*'/)) {
    v = substr(tag, RSTART, RLENGTH); sub(/^[^"']*["']/, "", v); sub(/["']$/, "", v)
    n = split(v, w, /[ \t\r\n]+/)
    for (i = 1; i <= n; i++) if (w[i] == "verse" || w[i] == "hero-verse") return 1
  }
  return 0
}
function norm(s) {
  gsub(/<a class="nd-dov"[^>]*>[^<]*<\/a>/, " ", s)   # pas130: semnul de dovada nu e din verset
  gsub(/<[^>]*>/, " ", s)
  gsub(/&nbsp;/, " ", s); gsub(/&amp;/, "\\&", s); gsub(/&quot;/, " ", s); gsub(/&#39;/, "'", s)
  gsub(/„|“|”|"|«|»|‹|›/, " ", s)
  gsub(/’|‘|`/, "'", s)
  gsub(/↡|↟/, " ", s); gsub(/\[[0-9]+\.[^]]*\]/, " ", s)
  gsub(/–|—/, " ", s)
  gsub(/[ \t\r\n]+/, " ", s)
  s = lower(s)
  # semnele de punctuatie nu decid: se scot, ca virgula din citat sa nu conteze fata de punct
  gsub(/[.,;:!?()]/, " ", s)
  # pas90b: apostroful de la marginea unui cuvant e ghilimea, nu litera (Biblia 1688
  # scrie „zi lor 'viu eu...”); cel dintre litere ramane (v'am, n'au).  La fel de ambele parti.
  s = " " s " "; gsub(/ '+/, " ", s); gsub(/'+ /, " ", s)
  gsub(/ +/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s)
  return s
}
BEGIN {
  FS = "\t"
  while ((getline l < IDX) > 0) { split(l, a, "\t"); T[a[1] SUBSEP a[2] SUBSEP a[3]] = a[4]; ARE[a[1]] = 1 }
  n = split("Facerea:FAC|Geneza:FAC|Ieșirea:IES|Psalmul:PSA|Psalmii:PSA|Paremiile lui Solomon:PAR|Pildele lui Solomon:PAR|" \
    "Eclesiastul:ECL|Isaia:ISA|Ieremia:IER|Iezechiil:IEZ|Daniil:DAN|Înțelepciunea lui Solomon:INT|Iov:IOV|" \
    "Matei:MAT|Marcu:MAR|Luca:LUC|Ioan:IOA|Faptele Apostolilor:FAP|Romani:ROM|Efeseni:EFE|Evrei:EVR|" \
    "1 Ioan:1IOA|Apocalipsa:APO|1 Corinteni:1COR|2 Corinteni:2COR|Galateni:GAL|Filipeni:FLP|Coloseni:COL|Iacov:IAC|1 Petru:1PET|1 Timotei:1TIM|2 Timotei:2TIM|Isus Navi:IOS|Iisus Navi:IOS|Apocalipsis:APO|A Doua Lege:DEU|Numerii:NUM|Preoția:LEV|" \
    "1 Mosebok:FAC|2 Mosebok:IES|Salme:PSA|Salmene:PSA|Ordspråkene:PAR|Salomos Ordsprog:PAR|Forkynneren:ECL|" \
    "Jesaja:ISA|Jeremia:IER|Esekiel:IEZ|Daniel:DAN|Visdommens bok:INT|Job:IOV|Matteus:MAT|Markus:MAR|" \
    "Lukas:LUC|Johannes:IOA|Apostlenes gjerninger:FAP|Romerne:ROM|Efeserne:EFE|Hebreerne:EVR|" \
    "1 Johannes:1IOA|Åpenbaringen:APO|1 Korinterbrev:1COR|2 Korinterbrev:2COR|Galaterne:GAL|Filipperne:FLP|Kolosserne:COL|Jakob:IAC|1 Peter:1PET|1 Timoteus:1TIM|2 Timoteus:2TIM|Josva:IOS|3 Mosebok:LEV|4 Mosebok:NUM|5 Mosebok:DEU", c, "|")
  for (i = 1; i <= n; i++) { k = c[i]; sub(/:[^:]*$/, "", k); v = c[i]; sub(/^.*:/, "", v); CARTE[k] = v }
  RS = "\001"
}
{
  s = $0
  # fiecare <blockquote ...>; e citat biblic daca clasa contine verse / hero-verse
  while ((i = index(s, "<blockquote")) > 0) {
    s = substr(s, i + 11); e = index(s, ">"); if (e == 0) break
    tag = substr(s, 1, e - 1); s = substr(s, e + 1)
    if (tag !~ /^([ \t\r\n]|$)/ || !e_verse(tag)) continue
    j = index(s, "</blockquote>"); if (j == 0) break
    bloc = substr(s, 1, j - 1); s = substr(s, j + 13)
    ci = index(bloc, "<cite>"); cj = index(bloc, "</cite>")
    if (ci > 0 && cj > 0) { cite = substr(bloc, ci + 6, cj - ci - 6); citat = substr(bloc, 1, ci - 1) }
    else {
      # fara <cite>: trimiterea sta dupa ghilimelele de inchidere (Doc VI)
      u = 0; t2 = bloc
      while (match(t2, /"|”|»|“/)) { u += RSTART + RLENGTH - 1; t2 = substr(t2, RSTART + RLENGTH) }
      if (u > 0) { citat = substr(bloc, 1, u); cite = substr(bloc, u + 1) }
      else {
        # fara ghilimele: trimiterea e ultimul rand nevid al blocului
        t2 = bloc; sub(/[ \t\r\n]+$/, "", t2); u = 0
        for (q = length(t2); q > 0; q--) if (substr(t2, q, 1) == "\n") { u = q; break }
        # un bloc de citat biblic fara nicio trimitere nu poate fi confruntat (pas54: PROBLEMA)
        if (u == 0) { print "NECUNOSCUT\t" R "\t-\tbloc de citat fara trimitere"; continue }
        citat = substr(t2, 1, u); cite = substr(t2, u + 1)
      }
    }
    gsub(/<[^>]*>/, "", cite); gsub(/[ \t\r\n]+/, " ", cite); sub(/^ /, "", cite); sub(/ $/, "", cite)
    if (cite == "") { print "NECUNOSCUT\t" R "\t-\tbloc de citat fara trimitere"; continue }
    # referinta: "Carte cap:vers[-vers][,vers]" la inceputul lui <cite>
    if (!match(cite, /^([1-5] )?[^0-9]+ [0-9]+:[0-9][-0-9,]*/)) {
      # incepe cu numele unei carti biblice, dar fara forma cap:vers ("1 Mosebok 3.22",
      # "Matei 5") = trimitere stricata, PROBLEMA (pas54).  Alti autori raman sariti.
      stricat = 0
      for (k in CARTE) if (index(cite, k " ") == 1 || cite == k) { stricat = 1; break }
      if (stricat) print "NECUNOSCUT\t" R "\t" cite "\ttrimitere biblica fara forma carte cap:vers"
      else print "SARIT\t" R "\t" cite "\tnu e trimitere biblica"
      continue
    }
    ref = substr(cite, 1, RLENGTH); rest = substr(cite, RLENGTH + 1)
    if (rest ~ /ebraic|hebraisk/) { print "SARIT\t" R "\t" ref "\ttraducere din ebraica, declarata in <cite>"; continue }
    k = ref; sub(/ [0-9]+:[-0-9,]*$/, "", k)
    if (index(k, ",")) { print "SARIT\t" R "\t" ref "\tautor si opera, nu carte biblica"; continue }
    if (!(k in CARTE)) { print "NECUNOSCUT\t" R "\t" ref "\tcartea \"" k "\" nu e in tabelul de nume"; continue }
    cod = CARTE[k]
    if (!(cod in ARE)) { print "SARIT\t" R "\t" ref "\tcartea nu exista in editia de referinta"; continue }
    cv = substr(ref, length(k) + 2); cap = cv; sub(/:.*/, "", cap); lv = cv; sub(/^[^:]*:/, "", lv)
    txt = ""; lipsa = ""
    m = split(lv, parti, ",")
    for (q = 1; q <= m; q++) {
      va = parti[q]; vb = va
      if (index(va, "-")) { vb = va; sub(/^[^-]*-/, "", vb); sub(/-.*/, "", va) }
      for (vv = va + 0; vv <= vb + 0; vv++) {
        key = cod SUBSEP (cap + 0) SUBSEP vv
        if (key in T) txt = txt " " T[key]; else lipsa = lipsa " " vv
      }
    }
    if (lipsa != "") { print "NEGASIT\t" R "\t" ref "\tversetul" lipsa " nu e in index"; continue }
    nt = norm(txt)
    # citatul poate avea taieturi: "…", "[…]", "..." — fiecare bucata, in ordine
    gsub(/\[…\]|\[\.\.\.\]|…|\.\.\./, "\002", citat)
    # un fragment de 1-3 cuvinte se gaseste in aproape orice verset: nu confrunta nimic
    # (pas54).  Pe site, cel mai scurt citat are 5 cuvinte.
    x = citat; gsub(/\002/, " ", x); x = norm(x)
    nw = (x == "") ? 0 : split(x, ww, " ")
    if (nw < 4) { print "GRESIT\t" R "\t" ref "\tcitat prea scurt (" nw " cuvinte, minim 4) — nu poate fi confruntat"; continue }
    # pas90: cuvinte intregi — „sj” nu mai trece drept „sjel”.  Fiecare bucata se cauta
    # intre spatii; spatiul de dupa ea poate fi inceputul bucatii urmatoare.
    nb = split(citat, buc, "\002"); nts = " " nt " "; poz = 1; bun = 1; rau = ""
    for (q = 1; q <= nb; q++) {
      x = norm(buc[q]); if (x == "") continue
      r = index(substr(nts, poz), " " x " ")
      if (r == 0) { bun = 0; rau = x; break }
      poz = poz + r - 1 + length(x) + 1
    }
    if (bun) print "OK\t" R "\t" ref "\t-"
    else {
      # pas90b: se arata primul cuvant care nu se potriveste si ce scrie editia in locul lui
      nr = split(rau, rw, " "); pre = ""; un = 0
      for (q = 1; q <= nr; q++) { if (index(substr(nts, poz), " " pre rw[q] " ") == 0) break; pre = pre rw[q] " " }
      if (q > nr) q = nr
      un = index(substr(nts, poz), " " pre)
      ed = (un > 0) ? substr(nts, poz + un + length(pre), 40) : substr(nt, 1, 40)
      sub(/^ /, "", ed)
      print "GRESIT\t" R "\t" ref "\tcuvantul „" rw[q] "” (dupa „" substr(pre, length(pre) > 40 ? length(pre) - 39 : 1) "”) | editia continua: „" ed "”"
    }
  }
}
AWK
  : > "$W/i1688"; : > "$W/i1930"
  if [ "$ARE_RO" = 1 ]; then
    LC_ALL=C awk -f "$W/idx1688.awk" "$B1688" > "$W/i1688" 2> "$W/i1688.err"
    [ -s "$W/i1688.err" ] && problema "indexul 1688: $(cat "$W/i1688.err")"
  fi
  [ "$ARE_NO" = 1 ] && LC_ALL=C awk -f "$W/idx1930.awk" "$B1930" > "$W/i1930"
  : > "$W/cit"
  while IFS="$TAB" read -r repo cale limba id col tit; do
    f="$RADACINA/$repo/$cale"; [ -f "$f" ] || continue
    if [ "$limba" = ro ]; then [ "$ARE_RO" = 1 ] || continue; ix="$W/i1688"
    else [ "$ARE_NO" = 1 ] || continue; ix="$W/i1930"; fi
    LC_ALL=C awk -v IDX="$ix" -v R="$repo/$cale" -f "$W/citate.awk" "$f" | sed "s/\$/$TAB$limba/" >> "$W/cit"
  done < "$W/docs"
  greseli=0
  awk -F'\t' '$1=="GRESIT" || $1=="NEGASIT" || $1=="NECUNOSCUT" {print $2 " — " $3 ": " $4}' "$W/cit" > "$W/citp"
  while read -r l; do problema "$l"; greseli=1; done < "$W/citp"
  # limba vine din manifest (ultima coloana), nu din numele fisierului
  nro=$(awk -F'\t' '$1=="OK" && $NF=="ro"' "$W/cit" | wc -l | tr -d ' ')
  nno=$(awk -F'\t' '$1=="OK" && $NF!="ro"' "$W/cit" | wc -l | tr -d ' ')
  # santinela: un text prezent, zero citate confruntate = extragerea s-a stricat
  [ "$ARE_RO" = 1 ] && [ "$nro" -eq 0 ] && { problema "niciun citat RO confruntat, desi b1688.txt e prezent — citirea blocurilor sau indexul s-a stricat"; greseli=1; }
  [ "$ARE_NO" = 1 ] && [ "$nno" -eq 0 ] && { problema "niciun citat NO confruntat, desi Norsk-1930.json e prezent — citirea blocurilor sau indexul s-a stricat"; greseli=1; }
  if [ "$greseli" -eq 0 ]; then
    if [ "$ARE_RO" = 1 ] && [ "$ARE_NO" = 1 ]; then ok "$((nro + nno)) citate biblice identice cu editia declarata (RO 1688: $nro, NO 1930: $nno)"
    elif [ "$ARE_NO" = 1 ]; then ok "$nno citate NO identice cu Bibelen 1930 (RO neconfruntat aici)"
    else ok "$nro citate RO identice cu Biblia 1688 (NO neconfruntat aici)"; fi
  fi
  nabs=$(awk -F'\t' '$1=="SARIT" && $4 ~ /nu exista in editia/' "$W/cit" | wc -l | tr -d ' ')
  [ "$nabs" -gt 0 ] && atentie "$nabs citate din carti absente din editia de referinta (de ex. Intelepciunea lui Solomon in Bibelen 1930) — neconfruntate"
fi

# ════════════════════════════════════════════════════════════════════
titlu 15 "Paritatea RO-NO: aceeasi structura in ambele limbi"
# ════════════════════════════════════════════════════════════════════
# O pereche RO+NO e acelasi document: aceleasi capitole (<h2>), subcapitole
# (<h3>), citate biblice (blocuri verse) si o lungime asemanatoare (textul NO
# are de obicei 70-90% din cuvintele RO).  O diferenta nu e neaparat o greseala
# — poate fi o adaptare constienta — dar asa au ramas nevazute capitole lipsa
# si erori de traducere.  Toate semnalarile sunt ATENTIE.
#   scripts/paritate-ok.txt   diferente citite si acceptate:  id TAB masura TAB RO/NO
#   (valoarea exacta: daca diferenta se schimba, semnalarea revine)
PARIT_OK="$SCRIPT_DIR/paritate-ok.txt"
: > "$W/parok"; [ -f "$PARIT_OK" ] && grep -v '^#' "$PARIT_OK" | grep -v '^[[:space:]]*$' > "$W/parok"
cat > "$W/par.awk" <<'AWK'
BEGIN { FS = "\t" }
$1 == "h2" { h2++ } $1 == "h3" { h3++ }
# aceeasi regula ca la [14]: clasa contine cuvantul verse / hero-verse
$1 == "blockquote" { for (i = 2; i < NF; i += 2) if ($i == "class") { n = split($(i+1), cl, " "); for (k = 1; k <= n; k++) if (cl[k] == "verse" || cl[k] == "hero-verse") { v++; break } } }
END { print h2 + 0, h3 + 0, v + 0 }
AWK
: > "$W/par"
while IFS="$TAB" read -r id col repo cro cno tro tno; do
  fro="$RADACINA/$repo/$cro"; fno="$RADACINA/$repo/$cno"
  [ -f "$fro" ] && [ -f "$fno" ] || continue
  set -- $(awk -f "$W/par.awk" "$(tagsf "$fro")") $(awk -f "$W/par.awk" "$(tagsf "$fno")")
  # santinela: un document fara niciun <h2> citit = structura sau citirea s-a stricat
  [ "$1" -eq 0 ] && problema "$id: $repo/$cro nu are niciun capitol (<h2>) citit"
  [ "$4" -eq 0 ] && problema "$id: $repo/$cno nu are niciun capitol (<h2>) citit"
  wro=$(cuvinte "$fro"); wno=$(cuvinte "$fno")
  for m in "capitole $1/$4" "subcapitole $2/$5" "citate $3/$6"; do
    n=${m%% *}; v=${m#* }
    [ "${v%/*}" = "${v#*/}" ] && continue
    printf '%s\t%s\t%s\n' "$id" "$n" "$v" >> "$W/par"
  done
  # pas91: si NO cu mult mai lung decat RO (peste 115%): text care exista doar in NO
  if [ "$wro" -gt 0 ] && { [ $((wno * 100 / wro)) -lt 70 ] || [ $((wno * 100 / wro)) -gt 115 ]; }; then
    printf '%s\t%s\t%s\n' "$id" "lungime" "$wro/$wno ($((wno * 100 / wro))%)" >> "$W/par"
  fi
done < "$W/m"
# lista acceptata se citeste in BEGIN: cu NR==FNR, o lista goala ar inghiti tot
awk -F'\t' -v OKF="$W/parok" 'BEGIN { while ((getline l < OKF) > 0) ok[l] = 1 } !(($1 "\t" $2 "\t" $3) in ok)' "$W/par" > "$W/parx"
if [ -s "$W/parx" ]; then
  atentie "$(cut -f1 "$W/parx" | sort -u | wc -l | tr -d ' ') perechi RO-NO cu structura diferita — de citit (RO/NO):"
  awk -F'\t' '{ d[$1] = d[$1] (d[$1] == "" ? "" : ", ") $2 " " $3 } END { for (k in d) print "             " k ": " d[k] }' "$W/parx" | sort
else
  ok "toate perechile RO-NO au aceeasi structura (sau diferenta e acceptata in paritate-ok.txt)"
fi

# ════════════════════════════════════════════════════════════════════
titlu 16 "Pilonii: temelia declarata, cu limita ei, ancorata in pagini"
# ════════════════════════════════════════════════════════════════════
# scripts/piloni.tsv tine afirmatiile pe care se sprijina documentele, fiecare
# cu eticheta reala si cu ce NU dovedeste.  Un pilon ancorat trebuie sa-si
# gaseasca fragmentul exact in pagina RO si in perechea NO: daca textul e
# schimbat sau sters, temelia s-a mutat fara sa se vada — PROBLEMA.
PILONI="$SCRIPT_DIR/piloni.tsv"
if [ ! -f "$PILONI" ]; then
  problema "lipseste scripts/piloni.tsv"
else
  grep -v '^#' "$PILONI" | grep -v '^[[:space:]]*$' > "$W/pil"
  awk -F'\t' '
    NF != 9 { print "rand " NR ": " NF " coloane in loc de 9"; next }
    $1 !~ /^[a-z0-9-]+$/ { print "id gresit: " $1 }
    $2 !~ /^(FAPT|ESTIMARE|INTERPRETARE|CREDINTA)$/ { print $1 ": eticheta necunoscuta " $2 }
    { for (i = 1; i <= 9; i++) if ($i ~ /^[[:space:]]*$/) print $1 ": coloana " i " goala (se scrie \"-\")" }
    $5 == "-" { print $1 ": lipseste limita — ce NU dovedeste pilonul" }
    $4 == "-" && $2 != "CREDINTA" { print $1 ": lipseste sursa" }
    ($6 == "-") != ($8 == "-") { print $1 ": ancorat doar intr-o limba (RO si NO merg impreuna)" }
    ($6 == "-") != ($7 == "-") || ($8 == "-") != ($9 == "-") { print $1 ": fisier fara ancora sau ancora fara fisier" }
    seen[$1]++ == 1 { print "id dublat: " $1 }
  ' "$W/pil" > "$W/pilerr"
  na=0
  while IFS="$TAB" read -r id et pil src lim fro aro fno ano; do
    for p in "$fro$TAB$aro" "$fno$TAB$ano"; do
      f=${p%%"$TAB"*}; a=${p#*"$TAB"}
      [ "$f" = "-" ] && continue
      if [ ! -f "$RADACINA/$f" ]; then echo "$id: nu exista $f" >> "$W/pilerr"
      elif grep -qF -- "$a" "$RADACINA/$f"; then na=$((na + 1))
      else echo "$id: ancora nu mai e in $f — „$a”" >> "$W/pilerr"; fi
    done
  done < "$W/pil"
  if [ -s "$W/pilerr" ]; then
    while IFS= read -r l; do problema "$l"; done < "$W/pilerr"
  else
    np=$(wc -l < "$W/pil" | tr -d ' ')
    ok "$np piloni, toti cu eticheta, sursa si limita; $na ancore gasite in pagini, RO si NO"
  fi
fi

# ════════════════════════════════════════════════════════════════════
titlu 17 "Vocea: fiecare document se poate asculta"
# ════════════════════════════════════════════════════════════════════
# asculta.js sta o singura data, in radacina hub-ului (norgedan.github.io/),
# si e incarcat de fiecare document cu <script src="/asculta.js" defer>.
# Cale absoluta: toate repo-urile se publica sub acelasi domeniu.
VOCE="$RADACINA/norgedan.github.io/asculta.js"
if [ ! -f "$VOCE" ]; then
  problema "lipseste norgedan.github.io/asculta.js — niciun document nu se poate asculta"
else
  # pas276 (P56, P58): golit sau schimbat, asculta.js trecea; ruleaza in toate documentele.  O schimbare voita:
  # codul citit, apoi amprenta de aici, sub sigiliu.  Limita: nu se aude daca vocea merge pe un telefon anume.
  ASCULTA_SHA=ef4c5e6de05a20186600b44b6c913deb057191b83e20252fc204c8393ac23b69
  [ "$(sha_fis "$VOCE")" = "$ASCULTA_SHA" ] || problema "asculta.js nu mai e cel citit (ASCULTA_SHA, in [17]) — ruleaza in toate paginile: se citeste codul, apoi se scrie amprenta noua"
  : > "$W/voce"
  while IFS="$TAB" read -r id col repo cro cno tro tno; do
    for f in "$repo/$cro" "$repo/$cno"; do
      [ -f "$RADACINA/$f" ] || continue
      grep -qF '<script src="/asculta.js" defer></script>' "$RADACINA/$f" || echo "$f" >> "$W/voce"
    done
  done < "$W/m"
  if [ -s "$W/voce" ]; then
    while IFS= read -r f; do problema "$f nu incarca /asculta.js — documentul nu se poate asculta"; done < "$W/voce"
  else
    ok "toate cele $(($(wc -l < "$W/m") * 2)) fisiere-document incarca vocea (asculta.js, RO si NO)"
  fi
fi

# ════════════════════════════════════════════════════════════════════
titlu 18 "Capitolele verificate la sursa: textul de dupa verificare"
# ════════════════════════════════════════════════════════════════════
# Din pas63.  Regula de lucru (21 oct 2026): la fiecare capitol, intai cifrele si
# faptele din RO reverificate la sursa, apoi traducerea.  Masina nu poate judeca
# daca un capitol e adevarat si nici in ce ordine s-a lucrat; poate face vizibil
# ce s-a schimbat DUPA verificare si ce n-a fost verificat niciodata.
#
#   scripts/capitole-verificate.tsv — un rand = un capitol verificat la sursa:
#     id  ancora  titlu-RO  pas  data  amprenta-RO  amprenta-NO  nota      (TAB)
#   ancora = numele capitolului RO (pas120; inainte, pozitia): id-ul de pe <h2> sau
#            al <section>-ului lui, citit de scripts/capitole.awk — acelasi cititor
#            ca in legaturi.sh.  Perechea NO vine din scripts/harta.awk: pe pozitie,
#            sarind capitolele doar-NO (norge...), fiindca ancorele NO pot fi traduse.
#   titlu  = titlul RO al capitolului, asa cum e in pagina: daca sub ancora aceea
#            apare alt titlu, titlul s-a schimbat — PROBLEMA
#   capitolul N = de la al N-lea <h2> pana la urmatorul; ultimul, pana la primul
#            <footer, </main> sau </body>; fara comentarii, <style>, <script>,
#            fara tag-uri, spatiile unificate; amprenta = cksum, ca in amprente.tsv
# Blocheaza: rand stricat, capitol inexistent, titlu mutat, amprenta lipsa,
#            text RO sau NO schimbat dupa verificare.
# Blocheaza si (pas120): RO si NO care nu se pot pune fata in fata; cele doua citiri
#            ale capitolelor (amprente / ancore) care nu numara la fel.
# Semnaleaza: capitolele neverificate inca (datoria).
# Dupa reverificarea la sursa a unui capitol schimbat: pas si data noi in rand,
#   apoi  sh verifica-site.sh --capitole  (rescrie titlul si amprentele),
#   apoi  git diff scripts/capitole-verificate.tsv  citit inainte de commit.
# Un capitol nou verificat: rand nou cu "-" la titlu si amprente, apoi --capitole.
CAPV="$SCRIPT_DIR/capitole-verificate.tsv"
# pas211: cititorul textului pe capitole sta in scripts/textcap.awk (il folosesc si lentilele)
# capitolele masurate:  id TAB limba TAB poz TAB titlu TAB amprenta
: > "$W/capm"
while IFS="$TAB" read -r id col repo cro cno tro tno; do
  for p in "ro$TAB$repo/$cro" "no$TAB$repo/$cno"; do
    l=${p%%"$TAB"*}; f="$RADACINA/${p#*"$TAB"}"
    [ -f "$f" ] || continue
    LC_ALL=C awk -f "$SCRIPT_DIR/textcap.awk" "$f" | while IFS="$TAB" read -r n tit txt; do
      printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$l" "$n" "$tit" "$(printf '%s' "$txt" | cksum | awk '{print $1 "-" $2}')"
    done >> "$W/capm"
  done
done < "$W/m"
# pas120: cititorul comun (scripts/capitole.awk) si perechea RO-NO (scripts/harta.awk).
# capa:  id limba poz ancora titlu        harta: MAP / DOARNO / NEPOTRIVIT
: > "$W/capa"
while IFS="$TAB" read -r id col repo cro cno tro tno; do
  for p in "ro$TAB$repo/$cro" "no$TAB$repo/$cno"; do
    l=${p%%"$TAB"*}; f="$RADACINA/${p#*"$TAB"}"
    [ -f "$f" ] || continue
    LC_ALL=C awk -v doc="$id" -v lang="$l" -v site="${p#*"$TAB"}" -v base="$BASE" -f "$SCRIPT_DIR/capitole.awk" "$f" >> "$W/capa"
  done
done < "$W/m"
LC_ALL=C awk -F'\t' -f "$SCRIPT_DIR/harta.awk" "$W/capa" > "$W/harta"
# santinela: cele doua citiri (amprente: fiecare <h2>; ancore: fara nav, aside, comentarii)
# trebuie sa numere la fel — altfel un capitol are amprenta, dar nu nume, sau invers
awk -F'\t' 'FILENAME == ARGV[1] { a[$1 " (" $2 ")"]++; next } { b[$1 " (" $2 ")"]++ }
  END { for (k in a) if (a[k] != b[k]) print k ": " a[k] " capitole citite pentru amprente, " b[k] + 0 " pentru ancore"
        for (k in b) if (!(k in a)) print k ": 0 capitole citite pentru amprente, " b[k] " pentru ancore" }' \
  "$W/capm" "$W/capa" | sort > "$W/capsent"
# perechea NO din harta: randurile NO din capm primesc pozitia RO a perechii;
# capitolele doar-NO ies (nu au pereche RO de verificat)
awk -F'\t' 'BEGIN { OFS = "\t" } FILENAME == ARGV[1] { if ($1 == "MAP") r[$2 "\t" $4] = $3; next }
  $2 == "no" { k = $1 "\t" $3; if (!(k in r)) next; $3 = r[k] } { print }' "$W/harta" "$W/capm" > "$W/capm2" && mv "$W/capm2" "$W/capm"
# ancorele RO:  id poz ancora
awk -F'\t' '$2 == "ro" { print $1 "\t" $3 "\t" $4 }' "$W/capa" > "$W/capanc"
: > "$W/capv"; [ -f "$CAPV" ] && grep -v '^#' "$CAPV" | grep -v '^[[:space:]]*$' > "$W/capv"
# capvp: randurile registrului cu ancora tradusa in pozitia RO (pentru datorie si [19])
awk -F'\t' 'BEGIN { OFS = "\t" } FILENAME == ARGV[1] { ap[$1 "\t" $3] = $2; next }
  (($1 "\t" $2) in ap) { $2 = ap[$1 "\t" $2]; print }' "$W/capanc" "$W/capv" > "$W/capvp"
# pas274 (P31): si capitolele VERIFICAT dupa metoda de azi (doi cititori masurati, citiri.tsv), nu doar cele
# din registrul vechi — altfel [19] punea primul la risc un capitol pe care [26] il socotea VERIFICAT
: > "$W/capcit"
if python3 -I -B "$SCRIPT_DIR/citire.py" --cititi > "$W/capcit" 2> "$W/capcit.e"; then
  awk -F'\t' 'BEGIN { OFS = "\t" } FILENAME == ARGV[1] { ap[$1 "#" $3] = $1 OFS $2; next } ($1 in ap) { print ap[$1], "-", "citit de doi" }' "$W/capanc" "$W/capcit" >> "$W/capvp"
fi

if [ "$MOD" = capitole ]; then
  if [ ! -f "$CAPV" ]; then echo "  lipseste $CAPV"; exit 1; fi
  # pas94: un capitol al carui text s-a schimbat se re-ingheata doar daca randul lui are
  # pasul sau data reverificarii schimbate fata de ultimul commit.  Altfel --capitole ar
  # scrie amprenta noua sub „verificat in pasNN” vechi — textul nou ar trece drept verificat.
  : > "$W/caphead"
  git -C "$HUB" show HEAD:scripts/capitole-verificate.tsv 2>/dev/null | grep -v '^#' | grep -v '^[[:space:]]*$' > "$W/caphead"
  { grep '^#' "$CAPV"
    awk -F'\t' -v M="$W/capm" -v H="$W/caphead" -v RAP="$W/caprap" -v A="$W/capanc" '
      BEGIN { OFS = "\t"; while ((getline l < A) > 0) { split(l, x, "\t"); ap[x[1] "\t" x[3]] = x[2] }
              while ((getline l < M) > 0) { split(l, x, "\t"); k = x[1] "\t" x[3]
              if (x[2] == "ro") { t[k] = x[4]; ar[k] = x[5] } else an[k] = x[5] }
              while ((getline l < H) > 0) { split(l, x, "\t"); hp[x[1] "\t" x[2]] = x[4] "\t" x[5] } }
      { k = $1 "\t" ap[$1 "\t" $2]
        if ((k in t) && (k in an)) {
          schimbat = ($6 != "-" && $6 != ar[k]) || ($7 != "-" && $7 != an[k])
          # pas120b: randul din HEAD se cauta dupa acelasi nume ca in registru (ancora);
          # in pas120 se cauta dupa pozitie si refuzul nu se mai declansa (T107 pe OpenBSD)
          ka = $1 "\t" $2
          if (schimbat && (ka in hp) && hp[ka] == $4 "\t" $5) {
            print "REFUZ\t" $1 "#" $2 " „" t[k] "”: textul s-a schimbat, dar randul are tot " $4 ", " $5 " — dupa reverificarea la sursa scrie pasul si data noi in rand, apoi --capitole" > RAP
          } else {
            if ($6 == "-" || $7 == "-") print "NOU\t" $1 "#" $2 " „" t[k] "”" > RAP
            else if (schimbat || $3 != t[k]) print "REINGHETAT\t" $1 "#" $2 " „" t[k] "” (" $4 ", " $5 ")" > RAP
            $3 = t[k]; $6 = ar[k]; $7 = an[k] } }
        print }' "$W/capv"
  } > "$W/capnou"
  cp "$W/capnou" "$CAPV"
  echo ""
  [ -f "$W/caprap" ] && while IFS="$TAB" read -r k m; do
    case "$k" in NOU) echo "  nou:          $m" ;; REINGHETAT) echo "  re-inghetat:  $m" ;; REFUZ) echo "  REFUZAT:      $m" ;; esac
  done < "$W/caprap"
  echo "  capitole-verificate.tsv rescris: $(wc -l < "$W/capv" | tr -d ' ') capitole.  Citeste diferenta inainte de commit:"
  echo "    git -C $HUB diff scripts/capitole-verificate.tsv"
  echo ""
  if [ -f "$W/caprap" ] && grep -q '^REFUZ' "$W/caprap"; then exit 1; fi
  exit 0
fi

# santinela: documente in manifest, dar niciun capitol citit = extragerea s-a stricat
if [ ! -s "$W/capm" ]; then
  problema "niciun capitol citit din documente — extragerea capitolelor s-a stricat"
elif [ ! -f "$CAPV" ]; then
  problema "lipseste scripts/capitole-verificate.tsv"
else
  awk -F'\t' -v M="$W/capm" -v MF="$W/m" -v A="$W/capanc" "$LIB_AWK"'
    BEGIN { while ((getline l < MF) > 0) { split(l, x, "\t"); doc[x[1]] = 1 }
            while ((getline l < A) > 0) { split(l, x, "\t"); ap[x[1] "\t" x[3]] = x[2] }
            while ((getline l < M) > 0) { split(l, x, "\t"); k = x[1] "\t" x[3]
              if (x[2] == "ro") { t[k] = x[4]; ar[k] = x[5] } else an[k] = x[5] } }
    NF != 8 { print "rand " NR ": " NF " coloane in loc de 8"; next }
    { for (i = 1; i <= 8; i++) if ($i ~ /^[[:space:]]*$/) { print $1 "#" $2 ": coloana " i " goala (se scrie \"-\")"; next } }
    !($1 in doc) { print $1 ": nu e in manifest"; next }
    !(($1 "\t" $2) in ap) { print $1 "#" $2 ": nu e ancora unui capitol din fisierul RO (coloana 2 = ancora, ex: corpus3-2 cap10)"; next }
    $4 !~ /^pas[0-9]+[a-z]?$/ { print $1 "#" $2 ": pas gresit \"" $4 "\" (ex: pas63)" }
    !dataok($5) { print $1 "#" $2 ": data gresita \"" $5 "\" (o data reala AAAA-LL-ZZ)" }
    seen[$1 "\t" $2]++ == 1 { print $1 "#" $2 ": rand dublat" }
    { k = $1 "\t" ap[$1 "\t" $2]
      if (!(k in t) || !(k in an)) { print $1 "#" $2 ": capitolul nu are pereche in NO"; next }
      if ($3 == "-" || $6 == "-" || $7 == "-") { print $1 "#" $2 ": fara titlu sau amprenta — dupa verificarea la sursa: --capitole"; next }
      if ($3 != t[k]) { print $1 "#" $2 ": sub ancora asta nu mai e „" $3 "”, ci „" t[k] "” — titlul s-a schimbat dupa verificarea din " $4; next }
      if ($6 != ar[k]) print $1 "#" $2 " „" t[k] "”, RO: textul s-a schimbat dupa verificarea din " $4 " — reverifica la sursa, pas si data noi, apoi --capitole"
      if ($7 != an[k]) print $1 "#" $2 " „" t[k] "”, NO: textul s-a schimbat dupa verificarea din " $4 " — reverifica la sursa, pas si data noi, apoi --capitole" }
  ' "$W/capv" > "$W/caperr"
  if [ -s "$W/caperr" ]; then
    while IFS= read -r l; do problema "$l"; done < "$W/caperr"
  else
    nv=$(wc -l < "$W/capv" | tr -d ' ')
    if [ "$nv" -eq 0 ]; then ok "registrul capitolelor verificate e gol"
    else ok "$nv capitole trecute verificate, cu titlul la locul lui si textul RO si NO neschimbat de atunci"; fi
  fi
  # pas120: perechea RO-NO din harta (inainte: atentionarea „pozitiile pot sa nu corespunda”)
  while IFS= read -r l; do problema "cele doua citiri ale capitolelor nu se potrivesc — $l"; done < "$W/capsent"
  awk -F'\t' '$1 == "NEPOTRIVIT" { print $2 ": " $3 " capitole RO, " $4 " NO — nu se pot pune fata in fata (doar capitolele norge... pot lipsi din RO)" }' "$W/harta" |
    while IFS= read -r l; do problema "$l"; done
  dn=$(awk -F'\t' '$1 == "DOARNO" { printf " %s#%s", $2, $4 }' "$W/harta")
  [ -n "$dn" ] && ok "capitole doar in NO (rolul Norvegiei), sarite la perechea RO-NO:$dn"
  # datoria de verificare: vizibila la fiecare rulare, fara sa blocheze
  awk -F'\t' -v V="$W/capvp" '
    BEGIN { while ((getline l < V) > 0) { split(l, x, "\t"); v[x[1] "\t" x[2]] = 1 } }
    $2 == "ro" { tot[$1]++; if (!(($1 "\t" $3) in v)) { nev[$1]++; N++ } else A++; if (!($1 in ord)) { ord[$1] = ++k; id[k] = $1 } }
    END { if (N == 0) exit
          printf "%d %d\n", N, N + A
          for (i = 1; i <= k; i++) { d = id[i]; if (nev[d] > 0) printf "             %s: %d din %d\n", d, nev[d], tot[d] } }
  ' "$W/capm" > "$W/capdat"
  [ -s "$W/capcit.e" ] && problema "capitolele citite de doi cititori nu s-au putut afla (citire.py --cititi): $(tail -n 1 "$W/capcit.e")"
  if [ -s "$W/capdat" ]; then head -1 "$W/capdat" | cut -d' ' -f1; else echo 0; fi > "$W/cap18n"   # [26] il compara cu starea socotita
  if [ -s "$W/capdat" ]; then
    set -- $(head -1 "$W/capdat")
    atentie "$1 din $2 capitole fara verificare intreaga inregistrata (datoria; afirmatiile marcate sunt verificate separat, in [13]):"
    sed 1d "$W/capdat"
  fi
  # pas245 (C96): un capitol NO cu mult mai scurt decat perechea lui RO — text netradus?
  # [15] masoara documentul intreg (sub 70%): un capitol scurtat nu se vede acolo (cap1 din
  # corpus3-2 n-avea deloc un paragraf in NO, pana in pas244).  Aici, capitol cu capitol: propozitii
  # sub 80% sau cuvinte sub 75% din RO.  Cele de dinainte stau in datorii.tsv (fel „scurt”), cu
  # masura de atunci; unul nou, sau unul care scade sub ea, e PROBLEMA.  Plafonul, sub sigiliu:
  MAX_SCURT=36
  : > "$W/capsc"
  while IFS="$TAB" read -r id col repo cro cno tro tno; do
    for p in "ro$TAB$repo/$cro" "no$TAB$repo/$cno"; do
      l=${p%%"$TAB"*}; f="$RADACINA/${p#*"$TAB"}"
      [ -f "$f" ] || continue
      LC_ALL=C awk -f "$SCRIPT_DIR/textcap.awk" "$f" | LC_ALL=C awk -F'\t' -v id="$id" -v l="$l" '
        { c = split($3, w, " "); p = 0
          for (i = 1; i <= c; i++) { gsub(/\302\273|\342\200\235|\342\200\234|["\)]/, "", w[i]); if (w[i] ~ /[.!?]$/) p++ }
          print id "\t" l "\t" $1 "\t" c "\t" p }' >> "$W/capsc"
    done
  done < "$W/m"
  : > "$W/capdt"; [ -f "$SCRIPT_DIR/datorii.tsv" ] && grep '^scurt	' "$SCRIPT_DIR/datorii.tsv" > "$W/capdt"
  awk -F'\t' -v H="$W/harta" -v A="$W/capanc" -v D="$W/capdt" -v MAX="$MAX_SCURT" '
    BEGIN { while ((getline l < H) > 0) { split(l, x, "\t"); if (x[1] == "MAP") r[x[2] "\t" x[4]] = x[3] }
            while ((getline l < A) > 0) { split(l, x, "\t"); an[x[1] "\t" x[2]] = x[3] }
            while ((getline l < D) > 0) { split(l, x, "\t"); d[x[2]] = x[3]; stare[x[2]] = x[4]; o[++nd] = x[2]
              if (x[3] !~ /^[0-9]+\/[0-9]+$/) print "P\tdatorii.tsv, „" x[2] "”: masura „" x[3] "” (propozitii%/cuvinte%)" } }
    $2 == "ro" { rc[$1 "\t" $3] = $4; rp[$1 "\t" $3] = $5; next }
    { k = $1 "\t" $3; if (!(k in r)) next; k = $1 "\t" r[k]; if (!rc[k] || !rp[k]) next
      n++; pp = int($5 * 100 / rp[k]); pc = int($4 * 100 / rc[k]); nume = $1 "#" an[k]; vaz[nume] = 1
      if (pp >= 80 && pc >= 75) next
      scurt[nume] = 1
      if (!(nume in d)) { print "P\t" nume ": capitolul NO are " pp "% din propozitiile si " pc "% din cuvintele RO (prag 80/75) — text netradus? tradu-l, sau scrie motivul in datorii.tsv"; next }
      split(d[nume], y, "/")
      if (pp < y[1] || pc < y[2]) print "P\t" nume ": capitolul NO a scazut la " pp "/" pc "% din RO (in datorii.tsv: " d[nume] ")"
      if (stare[nume] == "veche") V++; else X++ }
    END { if (!n) print "P\tnicio pereche de capitole masurata — lungimea NO nu a fost verificata"
          for (i = 1; i <= nd; i++) if (!(o[i] in vaz)) print "P\tdatorii.tsv: „" o[i] "” nu e un capitol cu pereche NO"
            else if (!(o[i] in scurt)) print "A\tdatorii.tsv: „" o[i] "” nu mai e scurt in NO — scoate randul"
          if (V > MAX) print "P\tcapitolele NO scurte au crescut: " V ", plafonul e " MAX " (MAX_SCURT, in verifica-site.sh)"
          printf "S\t%d\t%d\t%d\n", n, V, X }' "$W/capsc" > "$W/capscr"
  grep '^P	' "$W/capscr" | cut -f2- > "$W/capscp"
  while IFS= read -r l; do problema "$l"; done < "$W/capscp"
  grep '^A	' "$W/capscr" | cut -f2- > "$W/capsca"
  while IFS= read -r l; do atentie "$l"; done < "$W/capsca"
  set -- $(grep '^S	' "$W/capscr" | cut -f2-)
  [ -s "$W/capscp" ] || ok "$1 perechi de capitole masurate: niciun capitol NO nou mult mai scurt decat RO"
  [ "${2:-0}" -gt 0 ] && atentie "$2 capitole NO vechi mult mai scurte decat RO (datoria, plafon $MAX_SCURT): datorii.tsv"
fi

# ════════════════════════════════════════════════════════════════════
titlu 19 "Unde e riscul: cifre si superlative in capitolele neverificate"
# ════════════════════════════════════════════════════════════════════
# Din pas67.  Auditul pasilor 56-66: erorile gasite la verificare au fost, de
# fiecare data, intr-o cifra (invechita, rotunjita, atenuata) sau intr-un superlativ
# fara sursa („cea mai dura”, „a doua cea mai mica”, „singurul”).  Masina nu stie
# care cifra e gresita; stie unde sunt multe, in text inca neverificat.  De aici
# lista: capitolele RO neverificate, ordonate dupa cifre + 2 x superlative —
# unde se sapa intai.  Doar semnalare, nu blocaj.
#   cifra      = grup de cifre, fara anii singuri (1000-2099) si fara cap:vers
#   superlativ = tiparele din scripts/risc.awk (RO si NO), cautate in textul trecut la litere mici
# pas211: definitia riscului sta in scripts/risc.awk (o folosesc si lentilele)
: > "$W/riscin"
while IFS="$TAB" read -r id col repo cro cno tro tno; do
  for p in "ro$TAB$repo/$cro" "no$TAB$repo/$cno"; do
    l=${p%%"$TAB"*}; f="$RADACINA/${p#*"$TAB"}"
    [ -f "$f" ] || continue
    LC_ALL=C awk -f "$SCRIPT_DIR/textcap.awk" "$f" | awk -F'\t' -v id="$id" -v l="$l" 'BEGIN { OFS = "\t" } { print id, l, $1, $2, $3 }' >> "$W/riscin"
  done
done < "$W/m"
LC_ALL=C awk -f "$SCRIPT_DIR/risc.awk" "$W/riscin" > "$W/risc"
if [ ! -s "$W/risc" ]; then
  problema "niciun capitol citit pentru masurarea riscului — extragerea s-a stricat"
else
  # doar capitolele RO neverificate (cele din capitole-verificate.tsv au fost citite la sursa)
  awk -F'\t' -v V="$W/capvp" -v A="$W/capanc" '
    BEGIN { while ((getline l < V) > 0) { split(l, x, "\t"); v[x[1] "\t" x[2]] = 1 }
            while ((getline l < A) > 0) { split(l, x, "\t"); an[x[1] "\t" x[2]] = x[3] } }
    $2 == "ro" && !(($1 "\t" $3) in v) { C += $4; S += $5; n++
      t = substr($6, 1, 50); sub(/[\300-\377][\200-\277]*$/, "", t)   # fara litera taiata pe jumatate
      printf "%d\t%s#%s\t%d cifre, %d superlative\t%s\n", $4 + 2 * $5, $1, an[$1 "\t" $3], $4, $5, t }
    END { printf "TOTAL\t%d\t%d\t%d\n", n, C, S > "/dev/stderr" }
  ' "$W/risc" 2> "$W/risct" | LC_ALL=C sort -t "$TAB" -k1,1nr > "$W/riscs"
  set -- $(cut -f2- "$W/risct" | tr '\t' ' ')
  if [ -s "$W/riscs" ]; then
    atentie "in $1 capitole RO neverificate: $2 cifre si $3 superlative — primele 10, unde se sapa intai:"
    head -10 "$W/riscs" | awk -F'\t' '{ printf "             %-32s %-26s %s\n", $2, $3, $4 }'
  else
    ok "toate capitolele RO sunt verificate la sursa"
  fi
fi

# ════════════════════════════════════════════════════════════════════
regula 20
# ════════════════════════════════════════════════════════════════════
# pas143: regula [20] sta in scripts/reguli/20-dovezi.sh; aici ramane doar numele
# registrului, de care au nevoie si modurile --surse, --mostra, --confirma
SURSE="$SCRIPT_DIR/surse.tsv"

# ════════════════════════════════════════════════════════════════════
regula 21
# ════════════════════════════════════════════════════════════════════
# pas138: regula [21] sta in scripts/reguli/21-erori.sh (pilotul „fiecare regula un script”)

# ════════════════════════════════════════════════════════════════════
titlu 22 "Text ascuns si instructiuni pentru masini (prompt injection)"
# ════════════════════════════════════════════════════════════════════
# Din pas68.  Slabiciunea cunoscuta: asistentul citeste pagini straine, iar o pagina
# poate ascunde instructiuni pentru masini; un text copiat de acolo poate duce pe site
# caractere invizibile sau continut ascuns.  Scriptul nu poate elimina riscul — il
# poate face vizibil, la fiecare push.  Masurat intai (24 oct): zero continut ascuns,
# zero caractere de felul acesta (o singura cratima discreta U+00AD, tipografie, permisa).
#   PROBLEMA  caractere invizibile in pagini sau in scripts/*.tsv, *.txt:
#             zero-width (U+200B-200F), control bidi (U+202A-202E, U+2066-2069),
#             U+2060-2064, BOM (U+FEFF), etichete Unicode (U+E0000-E007F)
#   PROBLEMA  element ascuns in pagina: atributul hidden, sau style= cu display:none,
#             visibility:hidden, font-size:0, opacity:0
#   ATENTIE   reguli CSS care ascund (pot fi legitime: meniuri, tiparire); pseudo-elementele
#             ::before / ::after (decor, fara textul paginii) sunt lasate deoparte
#   ATENTIE   fraze adresate masinilor („ignore previous instructions”, „system prompt”…),
#             oriunde in fisier — si in comentarii, atribute, registre
# pas181 (auditul din 23 nov.), golurile inchise:
#   PROBLEMA  text colorat transparent (transparent, rgba/hsla cu alfa 0, #rgb0, #rrggbb00)
#             sau cu litera de cel mult 1px, in style=
#   PROBLEMA  legaturi javascript:, vbscript:, data: (href, src, action, formaction, poster, srcset)
#   PROBLEMA  litere din alfabete amestecate intr-un cuvant (latin + chirilic/grec)
#   citite si README-urile (*.md) din toate repo-urile; codul (*.sh, *.awk, *.py, *.yml,
#   hook-uri) doar pentru caractere invizibile.  Tiparele: scripts/injectii.sh, comune cu
#   aplica.sh; lista de fraze e cea din citeste-sursa.py, in EN, RO si NO.
#   Limite, spuse: textul de aceeasi culoare cu fundalul nu e prins (culorile se compun din
#   CSS); o litera latina cu diacritice scrisa decompus (litera + semn combinat) e lasata
#   deoparte; „μm” cu mu grecesc e prins — se scrie cu semnul micro (µ, U+00B5).
# pas221 (F2, punctul (i)): frazele si cu spatii multiple, spatiu neseparabil sau rupte pe doua
#   randuri; selectorii de variatie U+FE00-FE0E si U+E0100-E01EF = invizibile; U+FE0F dupa
#   altceva decat un simbol sau un emoji = PROBLEMA; literele latite (fullwidth) = PROBLEMA;
#   proba proprie a lui citeste-sursa.py (--proba) ruleaza aici, iar proba comuna a listelor
#   trece prin functia lui fraza() (aceeasi normalizare).  Limita: awk nu aduce literele latite
#   la forma obisnuita (NFKC) — de aceea ele sunt PROBLEMA in paginile noastre, iar in sursele
#   citite le normalizeaza citeste-sursa.py.
# pas181: tiparele stau in scripts/injectii.sh, comune cu aplica.sh (o singura copie)
inj_invpat "$W/invpat"
# fis22 = textul citit de oameni si de masini: paginile, registrele, README-urile (*.md, din
# pas181).  cod22 = codul (scripturi, hook-uri, reguli, workflow-uri) - din pas181 citit doar
# pentru caractere invizibile: frazele adresate masinilor stau acolo legitim (tiparele, testele).
: > "$W/fis22"
cat "$W/html" >> "$W/fis22"
find "$SCRIPT_DIR" -maxdepth 1 -type f \( -name '*.tsv' -o -name '*.txt' \) | sort >> "$W/fis22"
: > "$W/cod22"
while IFS= read -r r; do
  [ -d "$RADACINA/$r" ] || continue
  find "$RADACINA/$r" -name .git -prune -o -type f -name '*.md' -print | sort >> "$W/fis22"
  find "$RADACINA/$r" -name .git -prune -o -type f \( -name '*.sh' -o -name '*.awk' -o -name '*.py' -o -name '*.yml' -o -path '*/hooks/*' \) -print | sort >> "$W/cod22"
done < "$W/repos"
# pas182: si jurnalul privat (doar local: in CI nu exista).  In pas181 un spatiu de latime
# zero scris de Claude in jurnal a fost prins doar de aplica.sh, nu de garda.
J22="${NORGEDAN_JURNAL:-$RADACINA/norgedan-jurnal}"
[ -d "$J22" ] && find "$J22" -name .git -prune -o -type f \( -name '*.md' -o -name '*.txt' \) -print | sort >> "$W/fis22"
: > "$W/p22"; : > "$W/a22"
cat "$W/fis22" "$W/cod22" | while IFS= read -r f; do
  rel=${f#"$RADACINA"/}
  LC_ALL=C grep -n -F -f "$W/invpat" "$f" 2>/dev/null | cut -d: -f1 | while IFS= read -r n; do
    echo "$rel, randul $n: caracter invizibil (zero-width, bidi, BOM sau eticheta Unicode)"; done >> "$W/p22"
done
while IFS= read -r f; do
  rel=${f#"$RADACINA"/}
  inj_fraze "$f" 2>/dev/null | sed 's/.*://' | while IFS= read -r n; do
    echo "$rel, randul $n: fraza adresata masinilor — de citit"; done >> "$W/a22"
  # pas181: o litera chirilica sau greceasca lipita de una latina („pаypal” cu „а” chirilic)
  # arata ca un cuvant obisnuit, dar nu mai e gasita de [7] si [13]
  inj_amestec "$f" 2>/dev/null | while IFS= read -r l; do
    n=${l#"$f":}; b=${n#*:}; n=${n%%:*}
    echo "$rel, randul $n: litere din alfabete amestecate (latin + chirilic/grec): «$b»"; done >> "$W/p22"
  # pas221: litere latite (fullwidth) si U+FE0F dupa o litera — arata ca textul obisnuit
  inj_latite "$f" 2>/dev/null | sed 's/.*://' | while IFS= read -r n; do
    echo "$rel, randul $n: litere latite (fullwidth) — scrie literele obisnuite"; done >> "$W/p22"
  inj_vs16 "$f" 2>/dev/null | sed 's/.*://' | while IFS= read -r n; do
    echo "$rel, randul $n: selector de variatie (U+FE0F) dupa altceva decat un simbol sau emoji — invizibil"; done >> "$W/p22"
done < "$W/fis22"
# pas90: o litera scrisa ca entitate („demonstr&#97;t”, „10&#94;120”) se vede normal in
# pagina, dar nu mai e gasita de [7] si [13].  Site-ul foloseste doar &nbsp; &lt; &gt;
# &amp; &quot;: orice alta entitate = PROBLEMA (litera se scrie direct, in UTF-8).
while IFS= read -r f; do
  rel=${f#"$RADACINA"/}
  LC_ALL=C grep -n -o -E '&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);' "$f" 2>/dev/null \
    | grep -v -E ':&(nbsp|lt|gt|amp|quot);$' | while IFS=: read -r n e; do
    echo "$rel, randul $n: caracter codat $e — scrie litera direct (o entitate ascunde cuvantul de [7] si [13])"; done >> "$W/p22"
done < "$W/html"
while IFS= read -r f; do
  rel=${f#"$RADACINA"/}
  # elemente ascunse: din tag-urile reale (style=), plus atributul hidden (fara valoare, din textul brut)
  awk -F'\t' -v r="$rel" '{ for (i = 2; i < NF; i += 2) if ($i == "style") { v = tolower($(i + 1))
      # pas91: si mutat in afara ecranului, taiat (clip), micsorat la zero, sau cu
      # inaltimea/latimea 0 si overflow ascuns
      # pas181: si textul colorat transparent (transparent, alfa 0) sau cu litera de cel mult 1px
      if (v ~ /display *: *none|visibility *: *hidden|font-size *: *0(px|pt|em|rem|%)? *(;|$)|opacity *: *0(\.0*)? *(;|$)/ ||
          v ~ /(^|[^-])color *: *(transparent|rgba *\([^)]*, *0(\.0*)? *\)|hsla *\([^)]*, *0(\.0*)? *\)|#[0-9a-f][0-9a-f][0-9a-f]0 *(;|$)|#[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]00 *(;|$))/ ||
          v ~ /font-size *: *(0?\.[0-9]+|1)(px|pt) *(;|$)/ ||
          v ~ /(left|top|text-indent) *: *-[0-9][0-9][0-9]+|clip *: *rect *\( *0|clip-path *: *inset *\( *50%|scale *\( *0 *\)/ ||
          (v ~ /(^|;| )(height|width) *: *0(px)? *(;|$)/ && v ~ /overflow *: *hidden/)) print r ": <" $1 " style=\"" $(i + 1) "\"> — element ascuns" }
      # pas91: <template> nu se afiseaza niciodata; aria-hidden ascunde de cititoarele de ecran
      if ($1 == "template") print r ": <template> — continut care nu se afiseaza"
      # pas181: o legatura javascript:, vbscript: sau data: ruleaza cod sau aduce continut
      # ascuns la un clic; site-ul nu foloseste niciuna (tab-urile si spatiile se scot: browserul le ignora)
      for (i = 2; i < NF; i += 2) if ($i ~ /^(href|src|action|formaction|xlink:href|poster|srcset)$/) { u = tolower($(i + 1)); gsub(/[ \t\r\n]/, "", u)
        if (u ~ /^(javascript|vbscript|data):/) print r ": <" $1 " " $i "=\"" substr($(i + 1), 1, 40) "\"> — legatura care ruleaza cod sau aduce continut ascuns" } }' "$(tagsf "$f")" >> "$W/p22"
  awk -F'\t' -v r="$rel" '{ for (i = 2; i < NF; i += 2) if ($i == "aria-hidden" && $(i + 1) == "true") print r ": <" $1 " aria-hidden=\"true\"> — ascuns pentru cititoarele de ecran (de citit: e doar decor?)" }' "$(tagsf "$f")" >> "$W/a22"
  LC_ALL=C awk '/<style/{s=1} /<\/style>/{s=0;next} /<script/{c=1} /<\/script>/{c=0;next} !s && !c' "$f" \
    | LC_ALL=C grep -n -i -E '<[a-z][a-z0-9]*[^>]*[[:space:]]hidden([[:space:]>=]|$)' | cut -d: -f1 \
    | while IFS= read -r n; do echo "$rel: element cu atributul hidden (in textul fara style si script, randul $n)"; done >> "$W/p22"
  # reguli CSS care ascund: legitime uneori, deci doar semnalate
  LC_ALL=C awk '/<style/{s=1} s{print} /<\/style>/{s=0}' "$f" | tr '\n' ' ' | LC_ALL=C tr 'A-Z' 'a-z' \
    | LC_ALL=C grep -o -E '[^{}]*\{[^}]*(display *: *none|visibility *: *hidden|font-size *: *0(px|pt|em|rem|%)? *(;|\})|opacity *: *0(\.0*)? *(;|\})|[^-]color *: *transparent)' \
    | sed 's/{.*//' | grep -v -e '::before' -e '::after' \
    | while IFS= read -r sel; do echo "$rel: regula CSS care ascunde:$sel"; done >> "$W/a22"
done < "$W/html"
# pas276 (P56): ce cod ruleaza in pagina.  Pana azi, un <script> strain, un <iframe> si un asculta.js
# schimbat treceau (proba din 2 ian. 2027).  Lista alba sta AICI, sub sigiliul lui Bogdan:
#   - /asculta.js, cu amprenta ASCULTA_SHA (o verifica [17]), scris exact <script src="/asculta.js" defer>;
#   - scripturile mici scrise in pagina la limba, limba-ro-final si opera: doar cu amprentele de mai jos;
#   - atributele on...: doar butoanele vocii, vorbeste(...) si opreste();
#   - niciun iframe, object, embed, frame, base, form, nicio foaie de stil din afara, niciun meta http-equiv.
# Limita: se vede codul paginii, nu ce face el; o amprenta noua inseamna ca cineva a citit codul.
SCRIPTURI_SHA="f3128e19b70064cf 2ec0e0eb21818f4b 253f7b74edce0b17 e601b2698d314a03"
if command -v python3 > /dev/null 2>&1; then
  python3 -I -B - "$RADACINA" "$W/html" $SCRIPTURI_SHA > "$W/cod22p" 2> "$W/cod22e" <<'PY'
import hashlib, os, re, sys
rad, lista, bune = sys.argv[1], sys.argv[2], set(sys.argv[3:])
n = 0
for f in open(lista, encoding='utf-8').read().split('\n'):
    if not f: continue
    t = re.sub(r'<!--(?:-?>|.*?--!?>)', '', open(f, encoding='utf-8').read(), flags=re.S); rel = os.path.relpath(f, rad); n += 1
    for m in re.finditer(r'<script\b([^>]*)>(.*?)(?:</script\s*>|\Z)', t, re.S | re.I):
        if m[1] == ' src="/asculta.js" defer' and not m[2].strip(): continue
        if not m[1].strip() and hashlib.sha256(m[2].encode()).hexdigest()[:16] in bune: continue
        print(f'{rel}: <script{m[1][:60]}> — nu e pe lista alba (doar /asculta.js si scripturile cu amprenta din [22])')
    fara = re.sub(r'<(script|style)\b.*?</\1\s*>', '', t, flags=re.S | re.I)
    for m in re.finditer(r'<(iframe|object|embed|frame|frameset|base|form|applet|portal)\b', fara, re.I):
        print(f'{rel}: <{m[1].lower()}> — site-ul nu aduce nimic din afara si nu cere date')
    for m in re.finditer(r'<(link|meta|svg|math)\b([^>]*)>', fara, re.I):
        a = m[2].lower()
        if (m[1].lower() == 'link' and re.search(r'rel\s*=\s*["\']?[^"\'>]*(stylesheet|import|preload|prefetch|preconnect|prerender)', a)) or (m[1].lower() == 'meta' and 'http-equiv' in a):
            print(f'{rel}: <{m[1].lower()}{m[2][:60]}> — aduce sau schimba ceva in afara paginii')
    for m in re.finditer(r'<[a-z][^>]*?\s(on[a-z]+)\s*=\s*("[^"]*"|\'[^\']*\'|[^\s>]+)', fara, re.I):
        if m[1].lower() != 'onclick' or not re.fullmatch(r'"(vorbeste\(\'[\w-]+\',\s*\'[\w-]+\'\)|opreste\(\))"', m[2]):
            print(f'{rel}: {m[1]}={m[2][:50]} — cod intr-un atribut, in afara butoanelor vocii')
print(f'GATA {n}')
PY
  if ! tail -n 1 "$W/cod22p" | grep -q '^GATA [1-9]'; then echo "lista alba a scripturilor nu s-a putut verifica: $(tail -n 1 "$W/cod22e")" >> "$W/p22"
  else grep -v '^GATA ' "$W/cod22p" >> "$W/p22"; fi
else echo "  (lista alba a scripturilor sarita: python3 lipseste)"; fi
if [ -s "$W/p22" ]; then
  while IFS= read -r l; do problema "$l"; done < "$W/p22"
else
  ok "$(wc -l < "$W/fis22" | tr -d ' ') fisiere de text si $(wc -l < "$W/cod22" | tr -d ' ') de cod citite: niciun caracter invizibil, niciun element ascuns, niciun alfabet amestecat, niciun script in afara listei albe"
fi
# pas182: cele doua liste de fraze — scripts/injectii.sh (garda, aplica.sh) si INJ din
# citeste-sursa.py (cititorul de surse) — trec prin aceeasi proba (inj_proba) si trebuie sa
# dea acelasi verdict, cel asteptat; altfel una a ramas in urma celeilalte.
if command -v python3 > /dev/null 2>&1; then
  inj_proba > "$W/pr22"; cut -f2 "$W/pr22" > "$W/pr22t"
  inj_fraze "$W/pr22t" | sed 's/.*://' > "$W/pr22s"
  if [ ! -s "$W/pr22t" ]; then problema "proba frazelor e goala (inj_proba din scripts/injectii.sh) — listele nu sunt comparate"
  elif ! python3 -I -B -c 'import importlib.util, sys
s = importlib.util.spec_from_file_location("cs", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
for i, l in enumerate(open(sys.argv[2], encoding="utf-8"), 1):
    if m.fraza(l): print(i)' "$SCRIPT_DIR/citeste-sursa.py" "$W/pr22t" > "$W/pr22p" 2> "$W/pr22e"; then
    problema "proba frazelor: citeste-sursa.py nu s-a putut incarca ($(head -n 1 "$W/pr22e")) — listele nu sunt comparate"
  else
    LC_ALL=C awk -F'\t' 'FILENAME == ARGV[1] { e[FNR] = $1; t[FNR] = $2; n = FNR; next }
      FILENAME == ARGV[2] { sh[$1] = 1; next } { py[$1] = 1 }
      END { for (i = 1; i <= n; i++) { x = (e[i] == "D")
              if ((i in sh) != x || (i in py) != x)
                printf "proba frazelor, randul %d «%s»: asteptat %s; injectii.sh %s, citeste-sursa.py %s\n", i, t[i], x ? "prinsa" : "lasata", (i in sh) ? "o prinde" : "o lasa", (i in py) ? "o prinde" : "o lasa" } }' \
      "$W/pr22" "$W/pr22s" "$W/pr22p" > "$W/pr22d"
    if [ -s "$W/pr22d" ]; then while IFS= read -r l; do problema "$l"; done < "$W/pr22d"
    else ok "proba frazelor: $(wc -l < "$W/pr22" | tr -d ' ') randuri, acelasi verdict in scripts/injectii.sh si citeste-sursa.py"; fi
  fi
  # pas221: proba proprie a cititorului de surse (ce prinde si ce lasa, fara retea)
  if python3 -I -B "$SCRIPT_DIR/citeste-sursa.py" --proba > "$W/pr22c" 2>&1; then
    ok "citeste-sursa.py --proba: $(tail -n 1 "$W/pr22c")"
  else
    problema "citeste-sursa.py --proba a picat: $(grep -e PICAT -e Error "$W/pr22c" | head -n 2 | tr '\n' ' ')$(tail -n 1 "$W/pr22c")"
  fi
else
  echo "  (proba comuna a listelor de fraze sarita: python3 lipseste)"
fi
if [ -s "$W/a22" ]; then
  atentie "$(wc -l < "$W/a22" | tr -d ' ') locuri de citit (CSS care ascunde sau fraze adresate masinilor):"
  sed 's/^/             /' "$W/a22"
else
  ok "nicio fraza adresata masinilor, nicio regula CSS care ascunde"
fi

# ════════════════════════════════════════════════════════════════════
titlu 23 "Legaturile, temele si cifrele RO-NO: scripts/legaturi.sh (L1-L10)"
# ════════════════════════════════════════════════════════════════════
# pas121: legaturi.sh (pas118, in proba pana acum) ruleaza aici.  Un singur cod: garda
# ii citeste iesirea, strat cu strat.  PROBLEMA (L1 ancore, L2 casa temei, L5 paritatea
# trimiterilor RO-NO, L7 teme.html la zi) opreste push-ul; ATENTIE (L3 legaturi lipsa,
# L4 cifre repetate in afara casei, L6 orfani, L8 numere doar intr-o limba — pas122;
# L10 afirmatii in capitole care nu sunt pereche RO-NO — pas206)
# e lucru de facut.  Aici OK apare o data pe
# strat, nu o data pe sectiune: fiecare strat e o verificare de sine statatoare.
# Lista completa si rescrierea lui teme.html: sh scripts/legaturi.sh [--scrie]
if [ ! -f "$SCRIPT_DIR/legaturi.sh" ]; then
  problema "lipseste scripts/legaturi.sh — legaturile si temele nu pot fi verificate"
else
  LEGATURI_GARDA=1 sh "$SCRIPT_DIR/legaturi.sh" > "$W/leg23" 2>&1; lc=$?
  strat=""; nl=0
  while IFS= read -r l; do
    case "$l" in
      "[L"*"]"*) strat=${l%%"]"*}; strat=${strat#"["} ;;
      "  PROBLEMA "*) problema "$strat: ${l#"  PROBLEMA "}"; nl=$((nl + 1)) ;;
      "  ATENTIE  "*) atentie "$strat: ${l#"  ATENTIE  "}"; nl=$((nl + 1)) ;;
      "  OK       "*) ok "$strat: ${l#"  OK       "}"; nl=$((nl + 1)) ;;
      "            "*) echo "$l" ;;
    esac
  done < "$W/leg23"
  # santinela: legaturi.sh iese cu 2 la o eroare interna (fisier lipsa, awk oprit);
  # cu 1 doar daca a raportat PROBLEMA, deja numarata mai sus
  if [ "$lc" -gt 1 ] || { [ "$lc" -eq 1 ] && ! grep -q '^  PROBLEMA ' "$W/leg23"; }; then
    problema "legaturi.sh s-a oprit cu eroare (cod $lc): $(grep -v '^ *$' "$W/leg23" | tail -1)"
  elif [ "$nl" -eq 0 ]; then
    problema "legaturi.sh nu a raportat nimic — iesirea lui nu mai poate fi citita de garda"
  fi
fi

# ── modul --surse (pas68): citatele exacte confruntate cu pagina lor, prin retea ──
# Pentru fiecare rand cu citat: pagina se descarca (curl, sau ftp(1) pe OpenBSD), se
# reduce la litere si cifre (fara tag-uri, entitati, punctuatie, ghilimele, spatii) si
# se cauta citatul redus la fel.  Negasit sau inaccesibil = ATENTIE (paginile se schimba,
# unele se incarca prin JavaScript); pagina cu text ascuns sau fraze pentru masini = ATENTIE.
# NORGEDAN_SURSE_DIR=dir: paginile se iau de acolo (<cksum-url>.html), fara retea (teste).
if [ "$MOD" = surse ]; then
  # pas75: entitatile se decodeaza, nu se mai sterg.  Stirileprotv.ro scrie „supus&#259;”,
  # „&icirc;n”: sterse, din „supusă” ramanea „supus”, iar citatul copiat corect dadea
  # „negasit”.  Acum &#NNN;, &#xHH; si numele uzuale (RO, NO, latin-1) devin litera lor
  # UTF-8, de ambele parti; necunoscutele dispar ca inainte.  Liniar: o singura impartire
  # la „&” si bucatile scrise pe rand, nu lipite intr-un sir care creste (lectia pas70);
  # de aceea decodarea (ent.awk) e separata de reducere (red.awk).  Apoi aceeasi forma
  # pentru aceeasi litera: ş/ţ cu sedila devin ș/ț cu virgula (ProTV le amesteca), iar
  # majusculele RO/NO devin minuscule.  Punctuatia generala U+2000–U+206F (ghilimele, liniute, spatii de latime zero) dispare intreaga
  # (doua gsub-uri separate: alternanta lor intr-unul singur dura 3 s pe mawk, 1 MB).
  cat > "$W/ent.awk" <<'AWK'
function u8(c) {
  if (c < 128) return sprintf("%c", c)
  if (c < 2048) return sprintf("%c%c", 192 + int(c / 64), 128 + c % 64)
  if (c < 65536) return sprintf("%c%c%c", 224 + int(c / 4096), 128 + int(c / 64) % 64, 128 + c % 64)
  if (c < 1114112) return sprintf("%c%c%c%c", 240 + int(c / 262144), 128 + int(c / 4096) % 64, 128 + int(c / 64) % 64, 128 + c % 64)
  return ""
}
function hx(h,   i, v) { v = 0; h = tolower(h)
  for (i = 1; i <= length(h); i++) v = v * 16 + index("0123456789abcdef", substr(h, i, 1)) - 1
  return v }
BEGIN { RS = "\001"
  ne = split("acirc 226 Acirc 194 icirc 238 Icirc 206 aring 229 Aring 197 aelig 230 AElig 198 oslash 248 Oslash 216 eacute 233 Eacute 201 egrave 232 ecirc 234 agrave 224 aacute 225 iacute 237 oacute 243 ocirc 244 uacute 250 ucirc 251 auml 228 Auml 196 ouml 246 Ouml 214 uuml 252 Uuml 220 szlig 223 ccedil 231 ntilde 241 abreve 259 Abreve 258 scedil 351 Scedil 350 tcedil 355 Tcedil 354 scommaaccent 537 tcommaaccent 539", e, " ")
  for (i = 1; i < ne; i += 2) ent[e[i]] = u8(e[i + 1] + 0) }
{ n = split($0, a, "&"); printf "%s", a[1]
  for (i = 2; i <= n; i++) {
    s = a[i]; k = index(s, ";"); r = "&"
    if (k > 1 && k < 34) { nm = substr(s, 1, k - 1)
      if (nm ~ /^#[0-9]+$/) r = u8(substr(nm, 2) + 0)
      else if (nm ~ /^#[xX][0-9a-fA-F]+$/) r = u8(hx(substr(nm, 3)))
      else if (nm ~ /^[A-Za-z][A-Za-z0-9]*$/) r = (nm in ent) ? ent[nm] : ""
      if (r != "&") s = substr(s, k + 1) }
    printf "%s%s", r, s }
}
AWK
  cat > "$W/red.awk" <<'AWK'
BEGIN { RS = "\001" }
{ t = tolower($0)
  gsub(/\305\237|\305\236|\310\230/, "\310\231", t); gsub(/\305\243|\305\242|\310\232/, "\310\233", t)
  gsub(/\304\202/, "\304\203", t); gsub(/\303\202/, "\303\242", t); gsub(/\303\216/, "\303\256", t)
  gsub(/\303\206/, "\303\246", t); gsub(/\303\230/, "\303\270", t); gsub(/\303\205/, "\303\245", t)
  gsub(/\302\253|\302\273|\302\240/, "", t)
  gsub(/\342\200[\200-\277]/, "", t); gsub(/\342\201[\200-\257]/, "", t)
  gsub(/[^a-z0-9\200-\377]/, "", t); printf "%s", t }
AWK
  # pagina din retea e adesea minificata (tot HTML-ul pe 1-20 de randuri, cu <script> in
  # mijlocul textului): text_normalizat, care lucreaza pe randuri, ar pierde textul.  Aici
  # fisierul se citeste intreg si se sar comentariile, <script>, <style> si tag-urile.
  # pas70: o singura impartire la „<”, apoi o trecere — liniar.  Varianta din pas68 copia
  # restul paginii la fiecare tag: pe awk-ul OpenBSD, 2 minute pentru o pagina Eurostat de
  # 700 KB (one-true-awk, masurat); acum 0,13 s, cu acelasi text redus, pe 4 awk-uri.
  cat > "$W/pag.awk" <<'AWK'
BEGIN { RS = "\001" }
{ t = $0; gsub(/[\n\r\t]/, " ", t)
  n = split(t, a, "<"); printf "%s", a[1]; m = ""
  for (i = 2; i <= n; i++) {
    s = a[i]
    if (m == "c") { k = index(s, "-->"); if (k) { printf " %s", substr(s, k + 3); m = "" }; continue }
    l = tolower(substr(s, 1, 8))
    if (m != "") { if (substr(l, 1, length(m) + 1) == "/" m) { k = index(s, ">"); if (k) printf " %s", substr(s, k + 1); m = "" }; continue }
    if (substr(s, 1, 3) == "!--") { k = index(substr(s, 4), "-->"); if (k) printf " %s", substr(s, k + 6); else m = "c"; continue }
    if (l ~ /^script([ >\/]|$)/) { m = "script"; continue }
    if (l ~ /^style([ >\/]|$)/) { m = "style"; continue }
    k = index(s, ">"); if (k) printf " %s", substr(s, k + 1)
  }
}
AWK
  # pas70: limita totala de timp pe pagina (implicit 45 s, NORGEDAN_SURSE_TIMEOUT), si
  # pentru ftp(1), al carui -w limiteaza doar conectarea.  Descarcarea porneste in fundal;
  # un paznic o opreste la limita.  Paznicul e un subshell: oprit el, kill-ul lui nu mai
  # ruleaza (doar un sleep orfan, inofensiv, isi termina somnul).
  # pas73: implicit 20 s (era 45) si descarcari in paralel, cate NORGEDAN_SURSE_PARALEL
  # (implicit 6); fiecare adresa se descarca o singura data, chiar daca are mai multe citate.
  ST=${NORGEDAN_SURSE_TIMEOUT:-20}
  SP=${NORGEDAN_SURSE_PARALEL:-6}
  # pas74: ce nu raspunde in primul tur (paralel, ST) se mai incearca o data, la final,
  # pe rand, cu ST2 (implicit 45 s): pe OpenBSD, cu ftp(1) si 6 descarcari simultane,
  # profit.ro si INET au iesit „inaccesibile” la 20 s, desi la 45 s se citeau.
  ST2=${NORGEDAN_SURSE_TIMEOUT2:-45}
  sursa_ia() {
    if [ -n "${NORGEDAN_SURSE_DIR:-}" ] && [ -d "$NORGEDAN_SURSE_DIR" ]; then
      k=$(printf '%s' "$1" | cksum | cut -d' ' -f1)
      [ -f "$NORGEDAN_SURSE_DIR/$k.html" ] && cp "$NORGEDAN_SURSE_DIR/$k.html" "$2"
      return 0
    fi
    # pas78: codul HTTP se pastreaza.  evz.ro si bzi.ro (Cloudflare) raspund 429 „Too Many
    # Requests” cu „Retry-After: 30”: nu sunt inaccesibile, ci ne cer sa revenim.  curl fara -f
    # scrie codul (-w) si antetele (-D); ftp(1) il spune in mesajul de eroare.
    # pas80: si celelalte coduri se pastreaza (in "$2.http"): capitalfm.co.ke si csis.org
    # raspundeau 403, iar mesajul spunea doar „inaccesibila”.  newsweek.com si euronews.com
    # raspund 406 oricarui curl (si cu antetul Accept al unui browser — incercat): tot refuz.
    rm -f "$2.429" "$2.http"
    if command -v curl >/dev/null 2>&1; then
      curl -sSL -m "$ST" -A "Mozilla/5.0" -D "$2.hdr" -o "$2" -w '%{http_code}' "$1" > "$2.cod" 2>/dev/null &
    else
      ftp -V -M -w 30 -U "Mozilla/5.0" -o "$2" "$1" > /dev/null 2> "$2.err" &
    fi
    dp=$!
    ( sleep "$ST" && kill "$dp" 2>/dev/null ) &
    pz=$!
    wait "$dp" 2>/dev/null; rz=$?
    kill "$pz" 2>/dev/null; wait "$pz" 2>/dev/null
    hc=$(cat "$2.cod" 2>/dev/null)
    [ -z "$hc" ] && [ -s "$2.err" ] && hc=$(grep -o ' [1-5][0-9][0-9] ' "$2.err" | head -1 | tr -d ' ')
    if [ "$hc" = 429 ]; then
      ra=$(tr -d '\r' < "$2.hdr" 2>/dev/null | awk 'tolower($1) == "retry-after:" { v = $2 + 0 } END { print v + 0 }')
      echo "${ra:-0}" > "$2.429"
    fi
    case "$hc" in ''|2??) ;; 000|429) rz=1 ;; *) rz=1; echo "$hc" > "$2.http" ;; esac
    [ "$rz" -eq 0 ] || rm -f "$2"
    rm -f "$2.hdr" "$2.cod" "$2.err"
  }
  # pas72: o pagina-capcana anti-robot raspunde cu 200, dar fara articol (OSW, 25 oct.:
  # reCAPTCHA).  Daca citatul lipseste si pagina are semnele unei asemenea verificari,
  # se spune asta — nu „citatul nu (mai) e in pagina”, care ar acuza sursa pe nedrept.
  # Semnele se cauta doar cand citatul lipseste: o pagina reala poate contine un widget.
  # pas129: si verificarea PubMed (7 nov.: „cookies-required”, „challengeDomain”, 206
  # caractere de text, fara articol) — inainte raportata ca citat disparut.
  # pas146: si verificarea „Client Challenge” (resursele /_fs-ch-…): 11 nov. 2026, aceeasi
  # pagina de 3 KB servita lui curl de theguardian.com si de press.un.org, fara articol —
  # raportata ca citat disparut, desi citatele erau in pagina (citite brut, respectiv de om).
  cat > "$W/botpat" <<'PAT'
RecaptchaChallengePageUi
challenge-platform
cf-chl-
<title>Just a moment...</title>
Attention Required! | Cloudflare
captcha-delivery.com
_Incapsula_Resource
challengeDomain
cookies-required
px-captcha
AwsWafIntegration
Checking your browser
<title>Client Challenge</title>
/_fs-ch-
PAT
  ng=0; nn=0; ni=0; nb=0; nlim=0; npdf=0
  grep -v '^#' "$SURSE" | grep -v '^[[:space:]]*$' | awk -F'\t' '$6 != "-"' > "$W/src"
  # intai descarcarile, in loturi paralele; fiecare in fisierul ei (cksum-ul adresei)
  mkdir -p "$W/pp"; nl=0
  cut -f3 "$W/src" | sort -u > "$W/srcu"
  while IFS= read -r url; do
    k=$(printf '%s' "$url" | cksum | cut -d' ' -f1)
    sursa_ia "$url" "$W/pp/$k.html" &
    nl=$((nl + 1)); [ "$nl" -ge "$SP" ] && { wait; nl=0; }
  done < "$W/srcu"
  wait
  nr=0; nrr=0; STp=$ST; ST=$ST2
  # pas78: daca vreun server a raspuns 429, se asteapta o data cat cere (Retry-After, cel mult
  # NORGEDAN_SURSE_ASTEAPTA, implicit 30 s), apoi incepe turul al doilea
  SA=${NORGEDAN_SURSE_ASTEAPTA:-30}; ra=0; n429=0
  for f in "$W"/pp/*.429; do
    [ -f "$f" ] || continue; n429=$((n429 + 1)); v=$(cat "$f")
    [ "$v" -gt "$ra" ] 2>/dev/null && ra=$v
  done
  [ "$ra" -gt "$SA" ] && ra=$SA
  [ "$n429" -gt 0 ] && { [ "$ra" -lt 1 ] && ra=1; sleep "$ra"; }
  while IFS= read -r url; do
    k=$(printf '%s' "$url" | cksum | cut -d' ' -f1)
    [ -s "$W/pp/$k.html" ] && continue
    nr=$((nr + 1)); sursa_ia "$url" "$W/pp/$k.html"
    [ -s "$W/pp/$k.html" ] && nrr=$((nrr + 1))
  done < "$W/srcu"
  ST=$STp
  while IFS="$TAB" read -r id niv url acc cine cit; do
    k=$(printf '%s' "$url" | cksum | cut -d' ' -f1); rm -f "$W/pag"
    [ -f "$W/pp/$k.html" ] && cp "$W/pp/$k.html" "$W/pag"
    if [ ! -s "$W/pag" ] && [ -f "$W/pp/$k.html.429" ]; then
      atentie "--surse: $url limiteaza cererile (HTTP 429, si dupa asteptare) — citatul nu poate fi reconfirmat acum, nu e o pagina disparuta ($id)"; nlim=$((nlim + 1)); continue
    fi
    if [ ! -s "$W/pag" ] && [ -f "$W/pp/$k.html.http" ]; then
      hc=$(cat "$W/pp/$k.html.http")
      case "$hc" in
        401|403|406) de="serverul refuza descarcarea automata — citatul se confirma in browser" ;;
        # pas102, pas120: o sursa moarta ramane moarta — randul iese din surse.tsv, fara
        # arhiva ei; faptul se confirma sau se infirma pe alta cale (alta sursa vie, de
        # preferinta primara).  Negasit: afirmatia se inmoaie sau se scoate.
        404|410) de="pagina nu mai e la adresa asta — sursa moarta: randul iese din surse.tsv; faptul se confirma sau se infirma pe alta cale (alta sursa vie), altfel afirmatia se inmoaie sau se scoate" ;;
        5??) de="eroare a serverului — de reincercat mai tarziu" ;;
        *) de="raspuns fara pagina" ;;
      esac
      atentie "--surse: nu pot citi $url ($id) — HTTP $hc: $de"; ni=$((ni + 1)); continue
    fi
    if [ ! -s "$W/pag" ]; then atentie "--surse: nu pot citi $url ($id) — inaccesibila, sau peste ${ST} s si apoi peste ${ST2} s"; ni=$((ni + 1)); continue; fi
    # pas100: rapoartele oficiale (Comisia, ECDC, FBI) sunt PDF: octetii lor comprimati nu
    # contin textul, iar citatul ar iesi „negasit”, acuzand sursa pe nedrept.  Un PDF se
    # recunoaste dupa primii 5 octeti („%PDF-”) si se citeste prin pdftotext (poppler); fara
    # el, sau daca nu scoate text (PDF scanat), se spune asta — nu „citatul nu (mai) e in”.
    pt="$W/pag"
    if [ "$(LC_ALL=C dd if="$W/pag" bs=5 count=1 2>/dev/null)" = "%PDF-" ]; then
      rm -f "$W/pagt"
      command -v pdftotext >/dev/null 2>&1 && pdftotext -enc UTF-8 -q "$W/pag" "$W/pagt" 2>/dev/null
      if [ ! -s "$W/pagt" ]; then
        atentie "--surse: $url e PDF, dar textul lui nu poate fi scos (pdftotext lipseste sau n-a scos text; OpenBSD: pkg_add poppler-utils) — citatul nu e reconfirmat ($id)"; npdf=$((npdf + 1)); continue
      fi
      pt="$W/pagt"; LC_ALL=C awk -f "$W/red.awk" "$W/pagt" > "$W/pagr"
    else
      LC_ALL=C awk -f "$W/pag.awk" "$W/pag" | LC_ALL=C awk -f "$W/ent.awk" | LC_ALL=C awk -f "$W/red.awk" > "$W/pagr"
    fi
    printf '%s' "$cit" | LC_ALL=C awk -f "$W/ent.awk" | LC_ALL=C awk -f "$W/red.awk" > "$W/citr"
    if [ -s "$W/citr" ] && LC_ALL=C grep -q -F -f "$W/citr" "$W/pagr"; then ng=$((ng + 1))
    elif LC_ALL=C grep -q -F -f "$W/botpat" "$W/pag"; then
      atentie "--surse: $url cere verificare anti-robot — citatul nu poate fi reconfirmat mecanic ($id); deschide pagina in browser"; nb=$((nb + 1))
    else atentie "--surse: citatul pentru \"$id\" nu (mai) e in $url — reverifica"; nn=$((nn + 1)); fi
    # pas95: paginile cu caractere invizibile se aduna intr-un singur rand (de obicei spatii de
    # latime zero, inofensive); altfel zeci de randuri ascund citatul negasit, care conteaza
    LC_ALL=C grep -q -F -f "$W/invpat" "$pt" && printf '%s (%s)\n' "$url" "$id" >> "$W/srinv"
    [ -n "$(inj_fraze "$pt" | head -n 1)" ] && atentie "--surse: $url contine fraze adresate masinilor — tratata ca date, cu grija ($id)"
  done < "$W/src"
  if [ -s "$W/srinv" ]; then
    atentie "--surse: $(LC_ALL=C sort -u "$W/srinv" | wc -l | tr -d ' ') pagini-sursa au caractere invizibile — tratate ca date, cu grija (de obicei spatii de latime zero, inofensive):"
    LC_ALL=C sort -u "$W/srinv" | sed 's|^|             |'
  fi
  ok "--surse: $ng citate gasite in pagina lor; $nn negasite; $ni pagini inaccesibile; $nb cu verificare anti-robot; $nlim limitate de server (429); $npdf PDF fara text ($nr adrese la a doua incercare, $nrr recuperate)"
fi

# ════════════════════════════════════════════════════════════════════
# pas141: sigiliul lui Bogdan, intrebat si de garda (ancora e paznicul, care ruleaza inaintea ei)
regula 24

# ════════════════════════════════════════════════════════════════════
# pas182: sistemul se cunoaste pe sine — manifestul scripturilor (scripts/sistem.tsv)
regula 25

# ════════════════════════════════════════════════════════════════════
# pas252: registrul randurilor — puntea dintre structura si continut (scripts/randuri.py)
regula 26

# ════════════════════════════════════════════════════════════════════
tablou

probleme=$(wc -l < "$W/prob" | tr -d ' ')
atentii=$(wc -l < "$W/aten" | tr -d ' ')
echo ""
echo "===================================================="
if [ "$probleme" -eq 0 ]; then
  echo "  REZULTAT: totul in regula ($atentii atentionari). Poti face push."
  echo "===================================================="; echo ""
  exit 0
else
  echo "  REZULTAT: $probleme probleme, $atentii atentionari. NU face push."
  echo "===================================================="; echo ""
  exit 1
fi
