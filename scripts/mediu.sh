#!/bin/sh
# mediu.sh — mediul cu care lucram: ce e fiecare unealta si daca se poate verifica (pas220, F1).
#
# Regula 45 (nivelul 1, lantul de incredere): Claude ruleaza scriptul la pornirea fiecarei
# discutii si lipeste iesirea (regula 44).  Fara one-true-awk (awk-ul din OpenBSD) si fara un
# shell din familia pdksh (ksh-ul din OpenBSD; mksh e ruda lui) nu se raporteaza nimic drept
# verificat.  Scriptul doar CITESTE: nu schimba nimic, nu e in garda.
#
#   sh /home/bogdan/norgedan.github.io/scripts/mediu.sh          mediul de acum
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
#   3. verdictul: MEDIU OK (iese cu 0) sau MEDIU OPRIT (iese cu 1), cu ce lipseste, si caile de
#      comparat, alese explicit (nu „awk”).
# Grep: scriptul vede grep-ul din scripturi; un shell interactiv poate avea alta functie grep
# (la Claude: ugrep — lectia 22).
#
# Pentru --proba (si doar pentru ea): MEDIU_AWKS si MEDIU_SHS dau listele de cautat, iar
# MEDIU_FARA_PROBE=1 sare proba diferentelor (uneltele false nu ruleaza programe).

MEDIU_AWKS=${MEDIU_AWKS:-"awk nawk original-awk mawk gawk busybox"}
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
  if [ "$rau" -eq 0 ]; then echo "PROBA: toate verificarile au trecut ($nr)"; exit 0; fi
  echo "PROBA: $rau din $nr verificari au picat"; exit 1
fi

[ $# -eq 0 ] || { echo "folosire: sh mediu.sh [--proba]" >&2; exit 2; }

echo "== mediu.sh: mediul cu care lucram (regula 45)"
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
  echo "  (grep: cel din scripturi; un shell interactiv poate avea alta functie grep — lectia 22)"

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
  echo "Nimic nu se raporteaza drept verificat (identic, trece, pe patru awk-uri) pana nu se instaleaza (regula 45)."
  echo "Cum se repara in mediul lui Claude (Linux, apt): apt-get install -y original-awk gawk busybox mksh, apoi"
  echo "  update-alternatives --install /usr/bin/awk awk /usr/bin/original-awk 1 --slave /usr/bin/nawk nawk /usr/bin/original-awk"
  echo "  update-alternatives --set awk /usr/bin/original-awk   (pe OpenBSD, awk si ksh sunt in sistemul de baza)"
  exit 1
fi
echo "de comparat: AWK_OTA=$OTA   KSH=$PDK"
echo "MEDIU OK — se poate verifica."
exit 0
