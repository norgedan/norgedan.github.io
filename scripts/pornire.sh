#!/bin/sh
# pornire.sh (pas231, regula 11; amenintari.md A5) — atasamentele de la pornirea unei discutii noi,
# dintr-o singura comanda: folderul golit, copiile vechi sterse, stare.txt refacut, fiecare fisier
# copiat cu suma lui in stare.txt, verificata fata de repo.
#
# De ce: patru atasamente vechi in patru zile (5, 6, 7, 8 dec.) — din folderul vechi, din radacina
# Downloads, iar pe 8 dec. un folder intreg ramas de ieri, cu sume egale intre ele (prins de
# blob-urile din „raw”).  Comenzile de mana copiau si sumau doar DOCUMENTARE.md si stare.txt.
#
#   sh /home/bogdan/norgedan.github.io/scripts/pornire.sh [FISIER ...]
#        FISIER = numele unui fisier de lucru din radacina jurnalului sau a hub-ului
#        (de pilda amenintari.md audit-coerenta-2026-12-07.md); DOCUMENTARE.md vine mereu.
#   sh /home/bogdan/norgedan.github.io/scripts/pornire.sh --proba    se incearca pe foldere false
#
# Ce face, in ordine (aprobat de Bogdan pe 7 dec.; ora, pe 8 dec.):
#   0. verifica intai tot ce poate opri (numele cerute, repo-urile, pazitorul) — daca ceva lipseste,
#      se opreste INAINTE sa stearga ceva;
#   1. goleste Downloads/atasamente;
#   1b. (pas274, P34, P35; aprobat de Bogdan pe 1 ian. 2027) Downloads/pdf si Downloads/capturi: arata fiecare
#      fisier, cu „in jurnal” daca suma lui sta in norgedan-jurnal/citiri/pdf-sume.tsv, si intreaba:
#      „da” = sterge doar ce e in jurnal; „tot” = sterge tot ce a aratat; orice altceva = nu sterge nimic.
#      Un PDF folosit ca dovada intra intai in jurnal (il pune Claude, cu suma lui), abia apoi se sterge;
#   2. sterge din radacina Downloads doar copiile fisierelor proiectului: numele fisierelor din
#      radacina jurnalului (fara README*, LICENSE*), plus context-sesiune.html, status-proiect.html,
#      ghid-github-norgedan.html si stare.txt — spune fiecare fisier sters; altceva nu atinge;
#   3. scrie stare.txt: ora rularii (de comparat cu ultimul push), fiecare repo (commit, arbore,
#      mesaj, status fata de GitHub, dupa fetch), ora ultimului commit din hub si jurnal, suma
#      fiecarui fisier copiat, pazitorul;
#   4. copiaza DOCUMENTARE.md, fisierele cerute si stare.txt in Downloads/atasamente;
#   5. compara suma fiecarei copii cu a fisierului din repo — una diferita = PORNIRE OPRITA;
#   6. spune ce se ataseaza, sumele si comanda de golire de dupa atasare.
# Iesire: 0 PORNIRE OK; 1 PORNIRE OPRITA (stare.txt spune de ce); 2 folosire gresita.
# Variabilele PORNIRE_* sunt doar pentru --proba (folderele false).

LC_ALL=C; export LC_ALL

HUBD=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
RAD=${PORNIRE_RAD:-$(dirname "$HUBD")}
DOWN=${PORNIRE_DOWN:-$HOME/Downloads}
PAZ=${PORNIRE_PAZITOR:-$HOME/.norgedan/pazitor.sh}
REPOS=${PORNIRE_REPOS:-"norgedan.github.io norgedan-jurnal corpus corpus2 opera limba limba-ro-final"}
J="$RAD/norgedan-jurnal"
H="$RAD/norgedan.github.io"
STARE="$RAD/stare.txt"
AT="$DOWN/atasamente"
SUME="$J/citiri/pdf-sume.tsv"

# suma in forma lui OpenBSD (sha256); pe Linux, din sha256sum, in aceeasi forma
suma() {
  if command -v sha256 > /dev/null 2>&1; then
    sha256 "$1"
  else
    printf 'SHA256 (%s) = %s\n' "$1" "$(sha256sum "$1" | cut -d' ' -f1)"
  fi
}
sumah() { suma "$1" | sed 's/.* = //'; }

if [ "$1" = "--proba" ]; then
  [ $# -eq 1 ] || { echo "folosire: sh pornire.sh --proba" >&2; exit 2; }
  P=$(mktemp -d "${TMPDIR:-/tmp}/pornire-proba.XXXXXX") || exit 2
  trap 'rm -rf "$P"' EXIT HUP INT TERM
  G="git -c commit.gpgsign=false -c user.name=proba -c user.email=proba@example.invalid"
  pregateste() {
    rm -rf "$P/rad" "$P/down" "$P/origini"; mkdir -p "$P/rad" "$P/down/atasamente" "$P/origini"; : > "$P/raspuns"
    for r in norgedan.github.io norgedan-jurnal; do
      git init -q --bare "$P/origini/$r.git"
      git init -q "$P/rad/$r"
      git -C "$P/rad/$r" remote add origin "$P/origini/$r.git"
    done
    echo "jurnal de azi" > "$P/rad/norgedan-jurnal/DOCUMENTARE.md"
    echo "amenintarile de azi" > "$P/rad/norgedan-jurnal/amenintari.md"
    echo "readme jurnal" > "$P/rad/norgedan-jurnal/README.md"
    echo "contextul de azi" > "$P/rad/norgedan.github.io/context-sesiune.html"
    for r in norgedan.github.io norgedan-jurnal; do
      $G -C "$P/rad/$r" add -A; $G -C "$P/rad/$r" commit -qm "pas999: proba"
      $G -C "$P/rad/$r" push -q origin HEAD:main 2>/dev/null; git -C "$P/rad/$r" branch -q -M main
      git -C "$P/rad/$r" fetch -q origin; git -C "$P/rad/$r" branch -q -u origin/main main
    done
    mkdir -p "$P/down/pdf" "$P/down/capturi/al meu"
    echo "dovada pastrata" > "$P/down/pdf/Hotarare 32.pdf"; echo "dovada nepastrata" > "$P/down/pdf/nou.pdf"
    echo "captura" > "$P/down/capturi/Screenshot 1.png"; echo "al lui Bogdan" > "$P/down/capturi/al meu/x.png"
    mkdir -p "$P/rad/norgedan-jurnal/citiri"
    printf '%s\tHotarare 32.pdf\tx.tar.gz\n' "$(sumah "$P/down/pdf/Hotarare 32.pdf")" > "$P/rad/norgedan-jurnal/citiri/pdf-sume.tsv"
    echo "de ieri" > "$P/down/atasamente/vechi.txt"
    echo "DOCUMENTARE de ieri" > "$P/down/DOCUMENTARE.md"
    echo "context de ieri" > "$P/down/context-sesiune.html"
    echo "al lui Bogdan" > "$P/down/README.md"
    echo "al lui Bogdan" > "$P/down/poza.jpg"
    printf '#!/bin/sh\nexit 0\n' > "$P/paz.sh"
    mkdir -p "$P/cprau"; printf '#!/bin/sh\nfor d; do :; done\n[ -d "$d" ] && d="$d/stricat"\necho stricat > "$d"\n' > "$P/cprau/cp"
    chmod +x "$P/cprau/cp"
  }
  # ruleaza <shell> <PATH in fata sau -> <argumente...>; pune iesirea in $o si codul in $e
  ruleaza() {
    ps=$1; pf=$2; shift 2
    if [ "$pf" = - ]; then pp=$PATH; else pp="$pf:$PATH"; fi
    o=$(PATH="$pp" PORNIRE_RAD="$P/rad" PORNIRE_DOWN="$P/down" PORNIRE_PAZITOR="${PAZT-$P/paz.sh}" \
        PORNIRE_REPOS="norgedan.github.io norgedan-jurnal" $ps "$0" "$@" 2>&1 < "$P/raspuns"); e=$?
  }
  rau=0; nr=0
  PSH="sh"
  for k in ksh mksh; do command -v $k > /dev/null 2>&1 && { PSH="$PSH $k"; break; }; done
  verdict() {   # <descriere> <conditia, ca text de evaluat>
    nr=$((nr + 1))
    if eval "$2"; then printf '  ok      %-5s %s\n' "$ps" "$1"
    else printf '  GRESIT  %-5s %s  (iesire %s)\n' "$ps" "$1" "$e"; rau=$((rau + 1)); fi
  }
  for s in $PSH; do
    pregateste; PAZT="$P/paz.sh"; ruleaza "$s" - amenintari.md
    verdict "pornirea buna: iese 0, PORNIRE OK" '[ "$e" -eq 0 ] && printf "%s\n" "$o" | grep -q "PORNIRE OK"'
    verdict "folderul golit: fisierul de ieri a disparut" '[ ! -e "$P/down/atasamente/vechi.txt" ]'
    verdict "copiate exact DOCUMENTARE.md, amenintari.md, stare.txt" \
      '[ "$(cd "$P/down/atasamente" && ls | tr "\n" " ")" = "DOCUMENTARE.md amenintari.md stare.txt " ]'
    verdict "radacina Downloads: copiile vechi ale proiectului sterse" \
      '[ ! -e "$P/down/DOCUMENTARE.md" ] && [ ! -e "$P/down/context-sesiune.html" ]'
    verdict "radacina Downloads: fisierele lui Bogdan neatinse (README.md, poza.jpg)" \
      '[ -e "$P/down/README.md" ] && [ -e "$P/down/poza.jpg" ]'
    verdict "stare.txt: ora rularii" 'grep -q "^ora: [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]" "$P/rad/stare.txt"'
    verdict "stare.txt: suma fiecarui fisier copiat" \
      'grep -q "^SHA256 (.*norgedan-jurnal/amenintari.md) = " "$P/rad/stare.txt" && grep -q "^SHA256 (.*norgedan-jurnal/DOCUMENTARE.md) = " "$P/rad/stare.txt"'
    verdict "stare.txt: repo-urile cu status fata de GitHub si pazitor: 0" \
      'grep -q "^== norgedan-jurnal " "$P/rad/stare.txt" && grep -q "^## main...origin/main" "$P/rad/stare.txt" && grep -q "^pazitor: 0$" "$P/rad/stare.txt"'
    verdict "pdf si capturi, fara raspuns: nimic sters, lista aratata" \
      '[ -e "$P/down/pdf/Hotarare 32.pdf" ] && [ -e "$P/down/pdf/nou.pdf" ] && [ -e "$P/down/capturi/Screenshot 1.png" ] && printf "%s\n" "$o" | grep -q "in jurnal  .*Hotarare 32.pdf" && printf "%s\n" "$o" | grep -q "NU e in jurnal  .*nou.pdf"'
    pregateste; echo da > "$P/raspuns"; ruleaza "$s" -
    verdict "pdf, „da”: pleaca doar ce e in jurnal" \
      '[ "$e" -eq 0 ] && [ ! -e "$P/down/pdf/Hotarare 32.pdf" ] && [ -e "$P/down/pdf/nou.pdf" ] && [ -e "$P/down/capturi/Screenshot 1.png" ]'
    pregateste; echo tot > "$P/raspuns"; ruleaza "$s" -
    verdict "pdf si capturi, „tot”: folderele golite, subfolderul neatins" \
      '[ "$e" -eq 0 ] && [ ! -e "$P/down/pdf/Hotarare 32.pdf" ] && [ ! -e "$P/down/pdf/nou.pdf" ] && [ ! -e "$P/down/capturi/Screenshot 1.png" ] && [ -e "$P/down/capturi/al meu/x.png" ]'

    pregateste; ruleaza "$s" - nuexista.md
    verdict "nume inexistent: oprit, nimic sters inainte" \
      '[ "$e" -eq 1 ] && [ -e "$P/down/atasamente/vechi.txt" ] && [ -e "$P/down/DOCUMENTARE.md" ]'
    pregateste; ruleaza "$s" - ../stare.txt
    verdict "nume cu cale: refuzat, nimic sters" '[ "$e" -eq 1 ] && [ -e "$P/down/atasamente/vechi.txt" ]'
    pregateste; ruleaza "$s" "$P/cprau" amenintari.md
    verdict "copia stricata: SUMA DIFERITA, oprit" '[ "$e" -eq 1 ] && printf "%s\n" "$o" | grep -q "SUMA DIFERITA"'
    pregateste; rm -rf "$P/origini/norgedan-jurnal.git"; ruleaza "$s" -
    verdict "fetch picat: scris in stare.txt, oprit" '[ "$e" -eq 1 ] && grep -q "^FETCH ESUAT: norgedan-jurnal" "$P/rad/stare.txt"'
    pregateste; PAZT="$P/nu-e-aici.sh"; ruleaza "$s" -
    verdict "pazitorul lipsa: oprit, nimic sters inainte" '[ "$e" -eq 1 ] && [ -e "$P/down/atasamente/vechi.txt" ]'
    PAZT="$P/paz.sh"
  done
  if [ "$rau" -eq 0 ]; then echo "PROBA: toate verificarile au trecut ($nr)"; exit 0; fi
  echo "PROBA: $rau din $nr verificari au picat"; exit 1
fi

oprit() { echo "PORNIRE OPRITA: $*"; exit 1; }

# 0. tot ce poate opri, inainte de orice stergere
CERUTE="DOCUMENTARE.md"
for n in "$@"; do
  case "$n" in
    ''|*/*|.*) oprit "„$n” nu e un nume de fisier din radacina jurnalului sau a hub-ului (fara cale)" ;;
  esac
  case " $CERUTE " in *" $n "*) continue ;; esac
  CERUTE="$CERUTE $n"
done
SURSE=""
for n in $CERUTE; do
  src=""
  if [ -f "$J/$n" ]; then src="$J/$n"; elif [ -f "$H/$n" ]; then src="$H/$n"; fi
  [ -n "$src" ] || oprit "nu exista $n nici in $J, nici in $H — nimic nu s-a schimbat"
  SURSE="$SURSE $src"
done
for r in $REPOS; do
  [ -d "$RAD/$r/.git" ] || oprit "lipseste clona $RAD/$r — nimic nu s-a schimbat"
done
[ -f "$PAZ" ] || oprit "lipseste pazitorul ($PAZ) — nimic nu s-a schimbat"
[ -n "$DOWN" ] && [ -d "$DOWN" ] || oprit "lipseste folderul $DOWN"

# 1. folderul golit
mkdir -p "$AT" || oprit "nu pot face $AT"
rm -f "$AT"/*

# 1b. pdf-urile si capturile: intai lista, apoi intrebarea; fara raspuns nu se sterge nimic
mkdir -p "$DOWN/pdf" "$DOWN/capturi" || oprit "nu pot face $DOWN/pdf si $DOWN/capturi"
e_in_jurnal() { [ -s "$SUME" ] && grep -q "^$(sumah "$1")$(printf '\t')" "$SUME"; }
np=0
for f in "$DOWN/pdf"/* "$DOWN/capturi"/*; do
  [ -f "$f" ] || continue
  [ "$np" -eq 0 ] && echo "-- in Downloads/pdf si Downloads/capturi:"
  np=$((np + 1))
  if e_in_jurnal "$f"; then echo "  in jurnal  ${f#"$DOWN"/}"; else echo "  NU e in jurnal  ${f#"$DOWN"/}"; fi
done
if [ "$np" -gt 0 ]; then
  echo "Sterg? „da” = doar ce e in jurnal; „tot” = toate cele $np; Enter = nimic"
  rasp=""; read -r rasp || true
  for f in "$DOWN/pdf"/* "$DOWN/capturi"/*; do
    [ -f "$f" ] || continue
    case "$rasp" in da) e_in_jurnal "$f" || continue ;; tot) ;; *) break ;; esac
    rm -f "$f" && echo "  sters: ${f#"$DOWN"/}"
  done
fi

# 2. copiile vechi ale proiectului din radacina Downloads
for f in "$J"/* "$H/context-sesiune.html" "$H/status-proiect.html" "$H/ghid-github-norgedan.html" "$STARE"; do
  n=${f##*/}
  case "$n" in README*|LICENSE*) continue ;; esac
  [ -f "$f" ] || [ "$n" = stare.txt ] || continue
  if [ -f "$DOWN/$n" ]; then rm -f "$DOWN/$n" && echo "  sters din Downloads (copie veche): $n"; fi
done

# 3. stare.txt
rau=0
{
  echo "ora: $(date '+%Y-%m-%d %H:%M:%S %z') (pornire.sh)"
  for r in $REPOS; do
    git -C "$RAD/$r" fetch -q origin 2>/dev/null || { echo "FETCH ESUAT: $r"; }
    echo "== $r $(git -C "$RAD/$r" rev-parse --short HEAD) $(git -C "$RAD/$r" rev-parse --short 'HEAD^{tree}') $(git -C "$RAD/$r" log -1 --format=%s)"
    git -C "$RAD/$r" status -sb | head -1
  done
  echo "ultimul commit: hub $(git -C "$H" log -1 --format=%ci 2>/dev/null), jurnal $(git -C "$J" log -1 --format=%ci 2>/dev/null)"
  for src in $SURSE; do suma "$src"; done
  sh "$PAZ" --verifica 2>&1; echo "pazitor: $?"
} > "$STARE"
grep -q '^FETCH ESUAT' "$STARE" && rau=1
grep -q '^pazitor: 0$' "$STARE" || rau=1

# 4. copiile
for src in $SURSE "$STARE"; do cp "$src" "$AT/" || rau=1; done

# 5. sumele copiilor fata de repo
for src in $SURSE; do
  a=$(sumah "$src"); b=$(sumah "$AT/${src##*/}" 2>/dev/null)
  [ "$a" = "$b" ] || { echo "  SUMA DIFERITA: ${src##*/} (repo $a, copie ${b:-lipsa})"; rau=1; }
done

# 6. ce se ataseaza
echo ""
echo "-- de atasat, din $AT:"
for f in "$AT"/*; do suma "$f"; done
echo ""
cat "$STARE"
echo ""
echo "dupa atasare: rm -f $AT/*"
if [ "$rau" -eq 0 ]; then echo "PORNIRE OK — se ataseaza fisierele de mai sus si se lipeste aceasta iesire."; exit 0; fi
echo "PORNIRE OPRITA — vezi stare.txt (FETCH ESUAT, pazitor, SUMA DIFERITA)."; exit 1
