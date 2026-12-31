#!/bin/sh
# livrare.sh — controlul de livrare al lui Claude (28 dec. 2026): patch-ul se scrie doar daca niciun fisier nu e strain.
#
#   sh scripts/livrare.sh REPO IESIRE.patch [cale-noua-sau-stearsa-asteptata ...]
#
# De ce: la pas264, un rest de la Python (scripts/__pycache__/randuri.cpython-313.pyc) a intrat in
# patch-ul hub-ului.  aplica.sh si garda nu l-au oprit; a fost scos inainte de push.
# Opreste: resturi de lucru; un fisier nou sau sters nenumit in comanda; un binar in afara de
# citiri/*.tar.gz; o cale din mediul lui Claude in continut; zero fisiere de livrat.
# NU opreste: un text gresit intr-un fisier bun; un fisier strain numit din greseala in comanda.
# Niciun patch nu se face altfel (P7a, aprobat de Bogdan pe 28 dec. 2026).  Tiparul resturilor: REST_LUCRU, in
# injectii.sh, acelasi cu aplica.sh si cu [10].  Din pas265 in hub, cu teste in suita.  POSIX sh, fara extensii GNU.
[ $# -ge 2 ] && [ -d "$1/.git" ] || { echo "utilizare: sh $0 REPO IESIRE.patch [cale ...]" >&2; exit 2; }
sd=$(cd "$(dirname "$0")" && pwd)
[ -s "$sd/injectii.sh" ] || { echo "NU: lipseste $sd/injectii.sh (tiparele)" >&2; exit 2; }
. "$sd/injectii.sh"
r=$1; o=$2; shift 2; A=$*
PYTHONDONTWRITEBYTECODE=1; export PYTHONDONTWRITEBYTECODE
W=$(mktemp -d /tmp/livrare.XXXXXX) || exit 2
trap 'rm -rf "$W"' EXIT; trap 'exit 1' HUP INT TERM
rau=0; nu() { echo "NU: $1"; rau=1; }
git -C "$r" add -A || exit 2
git -C "$r" -c core.quotePath=false diff --cached --name-status --no-renames > "$W/ns" || exit 2
git -C "$r" -c core.quotePath=false diff --cached --numstat --no-renames > "$W/num" || exit 2
[ -s "$W/ns" ] || { echo "NU: nimic de livrat, deci nimic verificat"; exit 1; }
T=$(printf '\t')
while IFS="$T" read -r s f; do
  printf '%s\n' "$f" | grep -q -E -e "$REST_LUCRU" && nu "rest de lucru: $f"
  case $s in A|D)
    ok=0; for a in $A; do [ "$a" = "$f" ] && ok=1; done
    [ "$ok" = 1 ] || { [ "$s" = A ] && nu "fisier nou, nenumit in comanda: $f"; [ "$s" = D ] && nu "fisier sters, nenumit in comanda: $f"; } ;;
  esac
done < "$W/ns"
while IFS="$T" read -r a s f; do
  [ "$a" = - ] || continue
  case $f in citiri/*.tar.gz|og.png) ;; *) nu "binar neasteptat: $f" ;; esac
done < "$W/num"
git -C "$r" diff --cached -- . ':!citiri' | LC_ALL=C grep '^+' | LC_ALL=C grep '/home/cla[u]de' > "$W/cale" && { nu "cale din mediul lui Claude in continut:"; head -n 5 "$W/cale"; }
[ "$rau" = 0 ] || { echo "OPRIT: patch-ul nu se scrie"; exit 1; }
{ echo "Patch pentru aplica.sh"; git -C "$r" diff --cached --raw | sed 's/^/# raw: /'; echo; git -C "$r" diff --cached --binary; } > "$o" || exit 2
echo "ok: $(wc -l < "$W/ns" | tr -d ' ') fisiere, niciunul strain; fisiere noi sau sterse, numite: ${A:-niciunul}"
# pas272 (P25, P26): ce intra sub sigiliu o spune masina, cu tiparul paznicului insusi — nu Claude, din cap
P=$(sed -n 's/^ *for f in \(scripts.*\); do$/\1/p' "$sd/pazitor.sh")
[ -n "$P" ] || { echo "NU: nu gasesc in pazitor.sh ce pazeste sigiliul" >&2; rm -f "$o"; exit 2; }
cut -f2 "$W/ns" | while IFS= read -r f; do
  set -f; for p in $P; do case $f in $p) printf '%s\n' "$f"; break ;; esac; done; set +f
done > "$W/sig"
if [ -s "$W/sig" ]; then
  echo "de sigilat: $(wc -l < "$W/sig" | tr -d ' ') fisiere, aceleasi pe care le arata pazitor.sh --sigileaza:"; sed 's/^/       /' "$W/sig"
  echo "inainte de suita intreaga: sh scripts/teste-garda.sh --mutatii"
else echo "de sigilat: niciun fisier"; fi
