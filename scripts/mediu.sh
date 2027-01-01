#!/bin/sh
# mediu.sh — mediul cu care lucram: ce e fiecare unealta si daca se poate verifica (pas220, F1).
#
# Regula 7 (nivelul 1, lantul de incredere): Claude ruleaza scriptul la pornirea fiecarei
# discutii si lipeste iesirea (regula 7).  Fara one-true-awk (awk-ul din OpenBSD) si fara un
# shell din familia pdksh (ksh-ul din OpenBSD; mksh e ruda lui) nu se raporteaza nimic drept
# verificat.  Scriptul doar CITESTE, cu o exceptie: --repara schimba mediul lui Claude (doar Linux
# cu apt-get; pe OpenBSD refuza si nu atinge nimic).  Nu e in garda.
#
#   sh /home/bogdan/norgedan.github.io/scripts/mediu.sh          mediul de acum
#   sh /home/bogdan/norgedan.github.io/scripts/mediu.sh --repara (pas230, V7) mediul lui Claude refacut:
#                                         apt-get update, instalarea, „awk” pus pe one-true-awk, Biblia NO
#                                         (Norsk-1930.json, de la adresa din verifica.yml, ca in CI); apoi
#                                         verificarea din nou — verdictul il da ea, nu repararea
#   sh /home/bogdan/norgedan.github.io/scripts/mediu.sh --retea  (pas230) ce adrese raspund; fara verdict,
#                                         doar la cerere (pe OpenBSD nu iese singur in retea); din pas275
#                                         (P39) si actiunile GitHub din workflow-uri: versiunea noastra langa
#                                         ultima publicata („NOU”).  Claude il ruleaza la fiecare pornire;
#                                         nu schimba nimic: o versiune noua se propune, se citeste, se fixeaza
#   sh /home/bogdan/norgedan.github.io/scripts/mediu.sh --compara FISIER  (pas230) versiunile de aici
#                                         langa cele din iesirea lipita de Bogdan (date de azi, nu
#                                         o cifra scrisa in cod); fara verdict
#   sh /home/bogdan/norgedan.github.io/scripts/mediu.sh --proba  recunoasterea, pe unelte false facute de el
#                                         (fiecare caz ruleaza pe sh si pe primul shell pdksh gasit, ksh
#                                         sau mksh: capcanele familiei ksh se vad si unde sh e dash;
#                                         MEDIU_SH alege alt shell in locul lui sh)
#
# Ce arata:
#   1. sistemul; fiecare awk gasit (cale, versiune, familia RECUNOSCUTA din versiune, nu din nume:
#      pe 1 dec. „nawk” era mawk); fiecare shell (familia din KSH_VERSION); grep, sed, git,
#      python3, pdftotext, sha256, curl/ftp — ce e si unde;
#   2. proba diferentelor stiute, pe fiecare awk: ordinea for-in, octetii sub LC_ALL=C, {n} in
#      tipare; pe sed si grep: \t si \| (extensii GNU, pe OpenBSD nu merg — pas122b, pas202);
#   2b. semnarea git (pas230, V7): commit.gpgsign si gpg.format; ATENTIE cand git semneaza singur
#      (pas227: prima proba la U46 a trecut fiindca mediul lui Claude semna cu un program propriu);
#   3. verdictul: MEDIU OK (iese cu 0) sau MEDIU OPRIT (iese cu 1), cu ce lipseste, si caile de
#      comparat, alese explicit (nu „awk”).
# Grep: scriptul vede grep-ul din scripturi; un shell interactiv poate avea alta functie grep
# (la Claude: ugrep — lectia veche 22).
#
# Pentru --proba (si doar pentru ea): MEDIU_AWKS si MEDIU_SHS dau listele de cautat, iar
# MEDIU_FARA_PROBE=1 sare proba diferentelor (uneltele false nu ruleaza programe).

MEDIU_AWKS=${MEDIU_AWKS:-"awk nawk original-awk mawk gawk busybox"}
MEDIU_PACHETE="original-awk gawk busybox mksh"
MEDIU_HUB=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
MEDIU_RAD=${MEDIU_RADACINA:-$(dirname "$MEDIU_HUB")}   # MEDIU_RADACINA: doar pentru --proba
MEDIU_SHS=${MEDIU_SHS:-"ksh oksh mksh sh dash bash"}

# familia unui awk, din ce spune el despre sine
fel_awk() {
  v=$($1 --version 2>&1 < /dev/null | head -2 | tr '\n' ' ')
  case "$v" in
    *"GNU Awk"*) echo "gawk|$v"; return ;;
    *BusyBox*)   echo "busybox|$(echo "$v" | sed 's/ multi-call.*//')"; return ;;
    *mawk*)      echo "mawk|$v"; return ;;
    *"awk version 20"*) echo "one-true-awk|$v"; return ;;
  esac
  # a doua incercare: -V (pe OpenBSD 8.0, awk 20250116 raspunde si la --version — vazut pe 3 dec.)
  v1=$($1 -V 2>&1 < /dev/null | head -1)
  case "$v1" in *"awk version 20"*) echo "one-true-awk|$v1"; return ;; esac
  v2=$($1 -W version 2>&1 < /dev/null | head -1)
  case "$v2" in
    *mawk*) echo "mawk|$v2" ;;
    *)      echo "necunoscut|${v:-$v2}" ;;
  esac
}

# familia unui shell, din KSH_VERSION / BASH_VERSION
fel_sh() {
  v=$($1 -c 'echo "${KSH_VERSION:-}|${BASH_VERSION:-}"' 2>/dev/null < /dev/null)
  case "$v" in
    *"PD KSH"*)  echo "pdksh|${v%"|"*}" ;;
    *MIRBSD*)    echo "mksh|${v%"|"*}" ;;
    *93*"|")     echo "ksh93|${v%"|"*}" ;;
    "|"?*)       echo "bash|${v#"|"}" ;;
    "|")         echo "posix|fara KSH_VERSION" ;;
    *)           echo "necunoscut|$v" ;;
  esac
}

cale() {
  p=$(command -v "$1" 2>/dev/null) || return 1
  case "$p" in /*) ;; *) return 1 ;; esac
  r=$(readlink -f "$p" 2>/dev/null)
  if [ -n "$r" ] && [ "$r" != "$p" ]; then echo "$p -> $r"; else echo "$p"; fi
}

if [ "$1" = "--proba" ]; then
  P=$(mktemp -d "${TMPDIR:-/tmp}/mediu.XXXXXX") || exit 2
  trap 'rm -rf "$P"' EXIT HUP INT TERM
  fals() { printf '#!/bin/sh\n%s\n' "$2" > "$P/$1"; chmod +x "$P/$1"; }
  fals ota      'echo "awk version 20240728"'
  fals otav     'case "$1" in -V) echo "awk version 20240728" ;; *) echo "awk: unknown option $1 ignored" ;; esac'
  fals nawk     'echo "mawk 1.3.4 20240123"'
  fals gawk     'echo "GNU Awk 5.2.1, API 3.2"'
  fals awk      'echo "mawk 1.3.4 20240123"'
  fals ksh      'echo "@(#)PD KSH v5.2.14 99/07/13.2|"'
  fals mksh     'echo "@(#)MIRBSD KSH R59 2024/02/01|"'
  fals ksh93    'echo "Version AJM 93u+m/1.0.8|"'
  fals posix    'echo "|"'
  # pas230: comenzi false puse in fata PATH-ului; fiecare isi scrie apelul in $P/jurnal
  dir() { mkdir -p "$P/$1"; }
  falsd() { printf '#!/bin/sh\n%s\n' "$3" > "$P/$1/$2"; chmod +x "$P/$1/$2"; }
  dir lin; falsd lin uname 'echo Linux'; falsd lin id 'echo 0'
  falsd lin apt-get "echo \"apt-get \$*\" >> $P/jurnal"
  falsd lin update-alternatives "echo \"update-alternatives \$*\" >> $P/jurnal"
  falsd lin curl "echo \"curl \$*\" >> $P/jurnal; while [ \$# -gt 0 ]; do [ \"\$1\" = -o ] && echo '{}' > \"\$2\"; shift; done; exit 0"
  dir rau; falsd rau uname 'echo Linux'; falsd rau id 'echo 0'
  falsd rau apt-get "echo \"apt-get \$*\" >> $P/jurnal; exit 100"
  falsd rau update-alternatives "echo \"update-alternatives \$*\" >> $P/jurnal"
  dir obsd; falsd obsd uname 'echo OpenBSD'; falsd obsd id 'echo 0'
  falsd obsd apt-get "echo \"apt-get \$*\" >> $P/jurnal"
  dir git; falsd git git 'case "$*" in *commit.gpgsign*) echo true ;; *gpg.format*) echo ssh ;; *) echo "git version 2.43.0" ;; esac'
  dir ret; falsd ret curl "case \"\$*\" in *http*) echo \"curl \$*\" >> $P/jurnal; printf 200 ;; *) echo 'curl 8.5.0' ;; esac"
  falsd ret git 'case "$*" in *ls-remote*actions/checkout*) for t in v9.0.0 v99.0.9 v99.0.10 v99; do printf "aa\trefs/tags/%s\n" "$t"; done ;; *ls-remote*) exit 128 ;; *) echo "git version 2.43.0" ;; esac'
  dir c; fals c/awk 'echo "awk version 20240728"'; dir vid
  printf '%s\n' '== mediu.sh: mediul cu care lucram (regula 7)' \
    '  awk            /usr/bin/awk -> familia one-true-awk   (awk version 20250116 )' \
    '  ksh            /bin/ksh -> familia pdksh   (@(#)PD KSH v5.2.14 99/07/13.2)' > "$P/bogdan.txt"
  echo 'altceva' > "$P/strain.txt"
  rau=0; nr=0
  PSH=${MEDIU_SH:-sh}
  for k in ksh mksh; do command -v "$k" > /dev/null 2>&1 && { PSH="$PSH $k"; break; }; done
  caz() {  # caz <descriere> <awk-uri> <shell-uri> <iesire asteptata> <tipar asteptat>
    for ps in $PSH; do
      nr=$((nr + 1))
      o=$(MEDIU_AWKS="$2" MEDIU_SHS="$3" MEDIU_FARA_PROBE=1 $ps "$0" 2>&1); e=$?
      if [ "$e" -eq "$4" ] && printf '%s\n' "$o" | grep -qF -- "$5"; then
        printf '  ok      %-5s %s\n' "$ps" "$1"
      else
        printf '  GRESIT  %-5s %s  (iesire %s, asteptat %s; tiparul: %s)\n' "$ps" "$1" "$e" "$4" "$5"
        rau=$((rau + 1))
      fi
    done
  }
  echo "mediu.sh --proba: recunoasterea uneltelor, pe unelte false; shell-uri: $PSH"
  caz "one-true-awk si pdksh: se poate verifica"            "$P/ota"           "$P/ksh"   0 "MEDIU OK"
  caz "doar mawk: oprit"                                     "$P/nawk"          "$P/ksh"   1 "lipseste one-true-awk"
  caz "„nawk” care e mawk nu e luat drept one-true-awk"      "$P/nawk $P/gawk"  "$P/ksh"   1 "nawk -> familia mawk"
  caz "fara shell pdksh (doar POSIX): oprit"                 "$P/ota"           "$P/posix" 1 "lipseste un shell din familia pdksh"
  caz "ksh93 nu e din familia pdksh: oprit"                  "$P/ota"           "$P/ksh93" 1 "familia ksh93"
  caz "mksh e din familia pdksh: se poate verifica"          "$P/ota"           "$P/mksh"  0 "MEDIU OK"
  caz "caile de comparat sunt alese explicit"                "$P/nawk $P/ota"   "$P/ksh"   0 "AWK_OTA=$P/ota"
  caz "one-true-awk care raspunde doar la -V" "$P/otav"          "$P/ksh"   0 "familia one-true-awk"
  caz "„awk” implicit care nu e one-true-awk: spus, nu ascuns"   "$P/awk $P/ota"    "$P/ksh"   0 "ATENTIE „awk” de aici e familia mawk"
  caz "nicio unealta gasita: oprit, cu amandoua lipsurile"   "$P/nuexista"      "$P/nuexista" 1 "lipseste one-true-awk si un shell din familia pdksh"
  caz "oprit: spune si cum se repara"                        "$P/nawk"          "$P/ksh"   1 "Cum se repara in mediul lui Claude"
  # caz_r <descriere> <dir fals in PATH> <argumente> <iesire asteptata> <tipar in iesire> <jurnal asteptat, glob; „-” = gol>
  #       [awk-urile cautate; implicit $P/ota] [„biblie” = Norsk-1930.json exista deja]
  caz_r() {
    for ps in $PSH; do
      nr=$((nr + 1)); : > "$P/jurnal"; rm -rf "$P/rad"; mkdir -p "$P/rad/biblii"
      [ "$8" = biblie ] && echo '{}' > "$P/rad/biblii/Norsk-1930.json"
      o=$(PATH="$P/$2:$PATH" MEDIU_RADACINA="$P/rad" MEDIU_AWKS="${7:-$P/ota}" MEDIU_SHS="$P/ksh" MEDIU_FARA_PROBE=1 $ps "$0" $3 2>&1); e=$?
      j=$(tr '\n' ';' < "$P/jurnal")
      bun=1
      [ "$e" -eq "$4" ] || bun=0
      printf '%s\n' "$o" | grep -qF -- "$5" || bun=0
      if [ "$6" = - ]; then [ -z "$j" ] || bun=0; else case "$j" in $6) ;; *) bun=0 ;; esac; fi
      if [ "$bun" -eq 1 ]; then
        printf '  ok      %-5s %s\n' "$ps" "$1"
      else
        printf '  GRESIT  %-5s %s  (iesire %s, asteptat %s; tiparul: %s; jurnal: %s)\n' "$ps" "$1" "$e" "$4" "$5" "$j"
        rau=$((rau + 1))
      fi
    done
  }
  caz_r "--repara: apt-get update inaintea instalarii, apoi „awk” pe one-true-awk" lin --repara 0 "MEDIU OK" \
    "apt-get update*;apt-get install -y -qq $MEDIU_PACHETE;update-alternatives --install*;update-alternatives --set awk /usr/bin/original-awk;curl *"
  caz_r "--repara: Biblia NO lipsa, adusa de la adresa din verifica.yml" lin --repara 0 "Biblia NO: adusa" \
    "*;curl -fsSL --retry 3 -o $P/rad/biblii/Norsk-1930.json https://raw.githubusercontent.com/scrollmapper/bible_databases/*/Norsk.json;"
  caz_r "--repara: Biblia NO exista, nu se aduce din nou"     lin  --repara 0 "Biblia NO: exista" \
    "*;update-alternatives --set awk /usr/bin/original-awk;" "" biblie
  caz_r "--repara: verdictul il da verificarea de dupa"       lin  --repara 0 "verificarea, din nou" "apt-get update*"
  caz_r "--repara: update picat = oprit, fara instalare"      rau  --repara 1 "REPARARE ESUATA: apt-get update" "apt-get update*;"
  caz_r "--repara pe OpenBSD: refuza, nu atinge nimic"        obsd --repara 2 "aici nu se schimba nimic" -
  caz_r "semnarea git: commit.gpgsign=true spus ca ATENTIE"   git  ""       0 "ATENTIE git semneaza singur" -
  caz_r "--retea: adresele de care depinde lucrul"            ret  --retea  0 "https://github.com" "curl *https://github.com;curl *https://raw.githubusercontent.com;"
  caz_r "--retea: o versiune noua a unei actiuni e spusa (P39)" ret --retea  0 "NOU: v99.0.10" "curl *"
  caz_r "--retea: o actiune care nu s-a putut citi nu e „la zi”" ret --retea 0 "NECITIT" "curl *"
  caz_r "fara --retea: nicio iesire in retea"                 ret  ""       0 "MEDIU OK" -
  caz_r "--compara: versiunea awk de aici langa a lui Bogdan" vid  "--compara $P/bogdan.txt" 0 \
    "awk        awk version 20240728                     awk version 20250116                     DIFERA" - "$P/c/awk"
  caz_r "--compara: un fisier care nu e iesirea mediu.sh"     vid   "--compara $P/strain.txt" 2 "nu e o iesire mediu.sh" -
  if [ "$rau" -eq 0 ]; then echo "PROBA: toate verificarile au trecut ($nr)"; exit 0; fi
  echo "PROBA: $rau din $nr verificari au picat"; exit 1
fi

if [ "$1" = "--repara" ] && [ $# -eq 1 ]; then
  if [ "$(uname -s 2>/dev/null)" != Linux ] || ! command -v apt-get > /dev/null 2>&1; then
    echo "mediu.sh --repara: doar in mediul lui Claude (Linux, cu apt-get); aici nu se schimba nimic."
    exit 2
  fi
  S=""; [ "$(id -u 2>/dev/null)" = 0 ] || S=sudo
  echo "== mediu.sh --repara (regula 7): apt-get update, instalarea, „awk” pus pe one-true-awk"
  $S apt-get update -qq || { echo "REPARARE ESUATA: apt-get update (fara el, instalarea pica — 6 dec., exit 100)"; exit 1; }
  # shellcheck disable=SC2086
  $S env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $MEDIU_PACHETE || { echo "REPARARE ESUATA: apt-get install"; exit 1; }
  $S update-alternatives --install /usr/bin/awk awk /usr/bin/original-awk 1 --slave /usr/bin/nawk nawk /usr/bin/original-awk > /dev/null 2>&1
  $S update-alternatives --set awk /usr/bin/original-awk || { echo "REPARARE ESUATA: update-alternatives --set awk"; exit 1; }
  # Biblia NO: fara ea garda nu ruleaza ([14]); adresa se citeste din verifica.yml (o singura sursa, ca CI)
  NO="$MEDIU_RAD/biblii/Norsk-1930.json"
  if [ -s "$NO" ]; then
    echo "  Biblia NO: exista ($NO)"
  else
    U=$(sed -n 's|.*\(https://raw.githubusercontent.com/scrollmapper/[^ ]*/Norsk\.json\).*|\1|p' "$MEDIU_HUB/.github/workflows/verifica.yml" 2>/dev/null | head -1)
    [ -n "$U" ] || { echo "REPARARE ESUATA: nu gasesc adresa Bibliei NO in .github/workflows/verifica.yml"; exit 1; }
    mkdir -p "$MEDIU_RAD/biblii" && curl -fsSL --retry 3 -o "$NO" "$U" || { echo "REPARARE ESUATA: Biblia NO ($U)"; exit 1; }
    echo "  Biblia NO: adusa de la $U (aceeasi adresa ca CI)"
  fi
  echo "-- verificarea, din nou (verdictul il da ea, nu repararea):"
  sh "$0"; exit $?
fi

if [ "$1" = "--retea" ] && [ $# -eq 1 ]; then
  echo "== mediu.sh --retea: ce adrese raspund (fara verdict: reteaua nu opreste verificarea)"
  for u in https://github.com https://raw.githubusercontent.com; do
    if command -v curl > /dev/null 2>&1; then
      c=$(curl -sS -o /dev/null -m 10 -w '%{http_code}' "$u" 2>&1)
    else
      c="curl lipseste"
    fi
    printf '  %-34s %s\n' "$u" "$c"
  done
  # pas275 (P39): pe 1 ian. 2027 checkout era la 6.1.0, desi 7.0.1 iesise; nu o spunea nimeni
  echo "-- actiunile GitHub (workflow-uri): a noastra, ultima"
  na=0
  for x in $(cat "$MEDIU_HUB"/.github/workflows/*.yml 2>/dev/null | sed -n 's/^.*uses: *\([^@ ]*\)@[0-9a-f]* *# *\(v[0-9.]*\).*$/\1=\2/p' | sort -u); do
    na=$((na + 1)); a=${x%%=*}; v=${x#*=}
    u=$(git ls-remote --tags "https://github.com/$a" 2>/dev/null | sed -n 's/^.*refs\/tags\/\(v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$/\1/p' | sed 's/^v//' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
    if [ -z "$u" ]; then z="NECITIT"; elif [ "v$u" = "$v" ]; then z="la zi"; else z="NOU: v$u"; fi
    printf '  %-34s %-10s %s\n' "$a" "$v" "$z"
  done
  [ "$na" -gt 0 ] || echo "  NICIO actiune citita din workflow-uri (santinela)"
  exit 0
fi

if [ "$1" = "--compara" ] && [ $# -eq 2 ]; then
  [ -r "$2" ] || { echo "mediu.sh --compara: nu pot citi $2"; exit 2; }
  # santinela: fara antetul mediu.sh si fara un rand awk, nu se compara nimic (lipsa de date = oprit)
  if ! grep -q '^== mediu.sh' "$2" || ! grep -q '^  [^ ]*awk ' "$2"; then
    echo "mediu.sh --compara: $2 nu e o iesire mediu.sh (lipseste antetul sau randul awk)"; exit 2
  fi
  A=$(mktemp "${TMPDIR:-/tmp}/mediu-aici.XXXXXX") || exit 2
  trap 'rm -f "$A"' EXIT HUP INT TERM
  sh "$0" > "$A" 2>&1
  echo "== mediu.sh --compara: aici fata de iesirea lipita ($2); fara verdict — plasa e rularea testelor pe OpenBSD"
  awk '
    function ver(  s, i) {
      s = $0; sub(/\r$/, "", s)
      if ($2 == "lipseste") return "lipseste"
      sub(/^  [^ ]+ +/, "", s); i = index(s, "   ")
      if (i == 0) return "-"
      s = substr(s, i + 3); sub(/ +$/, "", s)
      if (s ~ /^\(.*\)$/) { s = substr(s, 2, length(s) - 2); sub(/ +$/, "", s) }
      if (s == "") s = "-"
      return substr(s, 1, 38)
    }
    function nume(  n) { n = $1; sub(/.*\//, "", n); return n }
    FNR == NR { if (/^  /) { n = nume(); if (!(n in A)) A[n] = ver() } next }
    /^  / { n = nume(); if (!(n in B)) B[n] = ver() }
    END {
      k = split("awk ksh sh git python3 pdftotext curl grep sed", L, " ")
      printf "  %-10s %-40s %-40s %s\n", "unealta", "aici", "la Bogdan", ""
      for (i = 1; i <= k; i++) {
        a = (L[i] in A) ? A[L[i]] : "lipseste"; b = (L[i] in B) ? B[L[i]] : "lipseste"
        printf "  %-10s %-40s %-40s %s\n", L[i], a, b, (a != b ? "DIFERA" : (a == "lipseste" ? "" : "la fel"))
      }
    }' "$A" "$2"
  exit 0
fi

[ $# -eq 0 ] || { echo "folosire: sh mediu.sh [--proba | --repara | --retea | --compara FISIER]" >&2; exit 2; }

echo "== mediu.sh: mediul cu care lucram (regula 7)"
echo "sistem: $(uname -sr 2>/dev/null)   data: $(date '+%Y-%m-%d %H:%M')"
echo ""
echo "-- awk (familia din versiune, nu din nume)"
OTA=""; AWKS=""; VAZUTE=" "; IMPL=""
for n in $MEDIU_AWKS; do
  c=$(cale "$n") || continue
  p=${c%% -> *}; real=${c##* -> }
  case "$n" in *busybox) cmd="$p awk" ;; *) cmd=$p ;; esac
  f=$(fel_awk "$cmd"); fam=${f%%"|"*}; ver=${f#*"|"}
  printf '  %-14s %s -> familia %s   (%s)\n' "$n" "$c" "$fam" "$ver"
  [ "${n##*/}" = awk ] && IMPL=$fam
  case "$VAZUTE" in *" $real "*) ;; *) VAZUTE="$VAZUTE$real "; AWKS="$AWKS $fam=$(echo "$cmd" | sed 's/ /|/g')" ;; esac
  [ "$fam" = one-true-awk ] && [ -z "$OTA" ] && OTA=$p
done
if [ -n "$IMPL" ] && [ "$IMPL" != one-true-awk ]; then
  echo "  ATENTIE „awk” de aici e familia $IMPL, nu one-true-awk: ce ruleaza cu „awk” nu e awk-ul de pe OpenBSD"
fi
echo ""
echo "-- shell"
PDK=""
for n in $MEDIU_SHS; do
  c=$(cale "$n") || continue
  p=${c%% -> *}
  f=$(fel_sh "$p"); fam=${f%%"|"*}; ver=${f#*"|"}
  printf '  %-14s %s -> familia %s   (%s)\n' "$n" "$c" "$fam" "$ver"
  case "$fam" in pdksh|mksh) [ -z "$PDK" ] && PDK=$p ;; esac
done

GIT=$(cale git) && {
  echo ""
  echo "-- semnarea git (pas230, V7)"
  gs=$(git config --global --get commit.gpgsign 2>/dev/null); gf=$(git config --global --get gpg.format 2>/dev/null)
  echo "  commit.gpgsign=${gs:-nesetat}   gpg.format=${gf:-nesetat}"
  [ "$gs" = true ] && echo "  ATENTIE git semneaza singur fiecare commit: un test care face commituri le face cu -c commit.gpgsign=false (pas227, U46)"
}

if [ -z "$MEDIU_FARA_PROBE" ]; then
  echo ""
  echo "-- celelalte unelte"
  for n in grep sed git python3 pdftotext sha256 sha256sum curl ftp; do
    c=$(cale "$n") || { printf '  %-14s lipseste\n' "$n"; continue; }
    p=${c%% -> *}
    case "$n" in
      grep|sed)          v=$($p --version 2>&1 < /dev/null | head -1)
                         case "$v" in *GNU*) ;; *) v="(fara --version GNU: probabil BSD) $v" ;; esac ;;
      git|curl)          v=$($p --version 2>&1 < /dev/null | head -1) ;;
      python3)           v=$($p -V 2>&1 < /dev/null) ;;
      pdftotext)         v=$($p -v 2>&1 < /dev/null | head -1) ;;
      *)                 v="" ;;
    esac
    printf '  %-14s %s   %s\n' "$n" "$c" "$v"
  done
  echo "  (grep: cel din scripturi; un shell interactiv poate avea alta functie grep — lectia veche 22)"

  echo ""
  echo "-- proba diferentelor stiute, pe fiecare awk"
  printf '  %-14s %-8s %-8s %s\n' familia for-in octeti '{n}'
  FORIN=""; OCT=""; INT=""
  for a in $AWKS; do
    fam=${a%%=*}; cmd=${a#*=}; cmd=$(echo "$cmd" | sed 's/|/ /g')
    fi_=$($cmd 'BEGIN { split("e d c b a", v, " "); for (i = 1; i <= 5; i++) x[v[i]]; s = ""; for (k in x) s = s k; print s }' 2>&1 < /dev/null)
    oc=$(printf '\310\231\n' | LC_ALL=C $cmd '{ print length($0) }' 2>&1)
    it=$($cmd 'BEGIN { if ("aa" ~ /^a{2}$/) print "da"; else print "nu" }' 2>&1 < /dev/null)
    printf '  %-14s %-8s %-8s %s\n' "$fam" "$fi_" "$oc" "$it"
    FORIN="$FORIN $fi_"; OCT="$OCT $oc"; INT="$INT $it"
  done
  uniq_n() { for w in $1; do echo "$w"; done | sort -u | wc -l | tr -d ' '; }
  [ "$(uniq_n "$FORIN")" -gt 1 ] && echo "  DIFERENTA ordinea for-in difera intre awk-uri: nicio iesire direct din for (k in ...) (pas209)"
  for o in $OCT; do [ "$o" = 2 ] || { echo "  DIFERENTA un awk nu citeste octetii sub LC_ALL=C (asteptat 2 pentru „s” cu virgula)"; break; }; done
  [ "$(uniq_n "$INT")" -gt 1 ] && echo "  DIFERENTA {n} in tipare nu merge la fel pe toate awk-urile: nu-l folosi"
  t=$(printf 'a\tb\n' | sed 's/\t/X/')
  [ "$t" = aXb ] && printf '%s\n' '  DIFERENTA sed de aici intelege \t (extensie GNU); pe OpenBSD nu — nu se scrie in scripturi (pas122b, pas202)'
  if echo ab | grep -q 'x\|a' 2>/dev/null; then
    printf '%s\n' '  DIFERENTA grep de aici intelege \| (extensie GNU); pe OpenBSD nu — grep -E (pas138)'
  fi
fi

echo ""
LIPSA=""
[ -n "$OTA" ] || LIPSA="one-true-awk"
if [ -z "$PDK" ]; then
  if [ -n "$LIPSA" ]; then LIPSA="$LIPSA si un shell din familia pdksh"; else LIPSA="un shell din familia pdksh"; fi
fi
if [ -n "$LIPSA" ]; then
  echo "MEDIU OPRIT — lipseste $LIPSA."
  echo "Nimic nu se raporteaza drept verificat (identic, trece, pe patru awk-uri) pana nu se instaleaza (regula 7)."
  echo "Cum se repara in mediul lui Claude (Linux, apt): sh $0 --repara"
  echo "  (apt-get update, apt-get install -y $MEDIU_PACHETE, „awk” pus pe one-true-awk, apoi verificarea din nou;"
  echo "  pe OpenBSD, awk si ksh sunt in sistemul de baza)"
  exit 1
fi
echo "de comparat: AWK_OTA=$OTA   KSH=$PDK"
echo "MEDIU OK — se poate verifica."
exit 0
