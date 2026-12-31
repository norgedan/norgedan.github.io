#!/bin/sh
# 25-sistem.sh - regula [25] a garzii norgedan (pas182): sistemul se cunoaste pe sine.
# Auditul din 23 nov. 2026: paginile au inventarul lor ([2]), scripturile nu aveau niciunul.
#
# scripts/sistem.tsv e manifestul scripturilor (vezi antetul lui).  Regula cere:
#   PROBLEMA  un script de pe disc (scripts/*.sh, *.awk, *.py, reguli/*.sh, hooks/*) fara rand,
#             sau un rand fara script; un rand stricat (6 coloane, nimic gol)
#   PROBLEMA  un script care nu se numeste in primele 3 randuri (antetul spune cine e)
#   PROBLEMA  un registru numit in citeste/scrie care nu exista; un registru de pe disc
#             (scripts/*.tsv, *.txt, reguli/reguli.tsv) pe care nu-l citeste nimeni
#   PROBLEMA  un apelant care nu e in lista si nu e Bogdan, Claude sau CI; un apelant care
#             nu-l pomeneste deloc pe cel chemat (regulile din reguli.tsv le cheama garda
#             prin registru, nu prin nume)
#   PROBLEMA  un script declarat „teste = da” pe care niciun test din teste-garda.sh nu-l
#             pomeneste (pas210): numele lui intr-un rand t T../u U.. sau intr-o mutatie
#             mut_T../mut_U..; o regula mutata (reguli/NN-*.sh) e pomenita si prin [NN]
#             intr-un rand t.  Fara teste-garda.sh sau fara niciun test citit: PROBLEMA.
#   ATENTIE   scripturile fara niciun test (coloana teste = nu)
# pas215 (regula 7, punctul 2): si registrul regulilor si lectiilor, scripts/reguli-proiect.tsv
# (vezi antetul lui) — fiecare G[NN] e o sectiune a garzii, fiecare U: un script sau un mod,
# fiecare test numit exista, aceleasi reguli si lectii ca in context-sesiune.html; o sectiune
# numita fara niciun test t: ATENTIE (PROBLEMA dupa punctul 5 din ordinea aprobata).
# pas234a (auditul regulilor, 9 dec., gasirea 1): coloana 8 a registrului e amprenta textului
# regulii din context; un text schimbat fara randul recitit = PROBLEMA.  tinta.tsv are 9 coloane:
# gravitatea (Grav, Mediu, Usor) la fiecare punct deschis, cifrele V (pornire, acum, tinta),
# ACCEPTAT doar cu motivul in nota; F11 nu se bifeaza cat timp V1-V6, V10, V11 sunt peste tinta.
# Limita, spusa: ce citeste si ce scrie un script e declarat, nu masurat; regula vede doar
# daca numele sunt reale, nu daca lista e completa.
#
# Chemare:  sh 25-sistem.sh <scripts> <pregatire>
# POSIX sh si awk.
SCRIPT_DIR=$1; W=$2
[ -d "$SCRIPT_DIR" ] && [ -d "$W" ] || { echo "utilizare: sh $0 <scripts> <pregatire>" >&2; exit 2; }
# pas183: raportorii vin din scripts/lib.sh (o singura copie a formei citite de garda)
[ -s "$SCRIPT_DIR/lib.sh" ] || { echo "lipseste scripts/lib.sh (raportorii comuni)" >&2; exit 2; }
. "$SCRIPT_DIR/lib.sh"

M="$SCRIPT_DIR/sistem.tsv"
if [ ! -s "$M" ]; then problema "lipseste scripts/sistem.tsv (manifestul scripturilor) sau e gol"; exit 0; fi
grep -v '^#' "$M" | grep -v '^[[:space:]]*$' > "$W/r25.m"
[ -s "$W/r25.m" ] || { problema "scripts/sistem.tsv nu are niciun rand — sistemul nu se cunoaste"; exit 0; }

# ce e pe disc
( cd "$SCRIPT_DIR" && for f in *.sh *.awk *.py reguli/*.sh hooks/*; do [ -f "$f" ] && echo "$f"; done ) | sort > "$W/r25.disc"
( cd "$SCRIPT_DIR" && for f in *.tsv *.txt reguli/reguli.tsv; do [ -f "$f" ] && echo "$f"; done ) | sort > "$W/r25.reg"
grep -v '^#' "$SCRIPT_DIR/reguli/reguli.tsv" 2>/dev/null | cut -f2 > "$W/r25.rg"
: > "$W/r25.p"; : > "$W/r25.nu"; : > "$W/r25.da"

awk -F'\t' -v DF="$W/r25.disc" -v RF="$W/r25.reg" -v GF="$W/r25.rg" -v P="$W/r25.p" -v NU="$W/r25.nu" -v DA="$W/r25.da" '
  BEGIN { while ((getline l < DF) > 0) disc[l] = 1
          while ((getline l < RF) > 0) reg[l] = 1
          while ((getline l < GF) > 0) rg[l] = 1 }
  { if (NF != 6) { print "sistem.tsv, randul „" $1 "”: " NF " coloane in loc de 6" > P; next }
    for (i = 1; i <= 6; i++) if ($i == "") { print "sistem.tsv, randul „" $1 "”: coloana " i " goala (pune -)" > P; next }
    if ($1 in are) print "sistem.tsv: „" $1 "” de doua ori" > P
    are[$1] = 1
    if (!($1 in disc)) print "sistem.tsv: „" $1 "” nu exista pe disc (scripts/" $1 ")" > P
    for (c = 3; c <= 4; c++) { n = split($c, x, ",")
      for (j = 1; j <= n; j++) { if (x[j] == "-" || index(x[j], ":")) continue
        if (!(x[j] in reg)) print "sistem.tsv, „" $1 "”: registrul „" x[j] "” nu exista in scripts/" > P
        if (c == 3) citit[x[j]] = 1 } }
    n = split($5, x, ",")
    for (j = 1; j <= n; j++) { a = x[j]
      if (a == "Bogdan" || a == "Claude" || a == "CI") continue
      apel[$1 "\t" a] = 1 }
    if ($6 == "da") print $1 > DA
    if ($6 == "nu") print $1 > NU
    else if ($6 != "da" && $6 != "garda") print "sistem.tsv, „" $1 "”: teste = „" $6 "” (da, garda sau nu)" > P }
  END { for (d in disc) if (!(d in are)) print "scripts/" d " nu e in sistem.tsv — orice script spune cine e, ce citeste, ce scrie si cine il cheama" > P
        for (r in reg) if (!(r in citit)) print "registrul scripts/" r " nu e citit de niciun script din sistem.tsv — cine il foloseste?" > P
        for (k in apel) { split(k, y, "\t")
          if (!(y[2] in are)) { print "sistem.tsv, „" y[1] "”: apelantul „" y[2] "” nu e in lista (nici Bogdan, Claude, CI)" > P; continue }
          print k > (P ".apel") } }' "$W/r25.m" || { problema "[25] citirea lui sistem.tsv s-a oprit cu eroare (awk) — manifestul nu e verificat"; exit 0; }

# un apelant numit chiar il pomeneste pe cel chemat (numele fisierului, in textul apelantului)
if [ -f "$W/r25.p.apel" ]; then
  while IFS="$(printf '\t')" read -r cel cine; do
    b=$(basename "$cel")
    if grep -q -F "$b" "$SCRIPT_DIR/$cine" 2>/dev/null; then continue; fi
    if [ "$cine" = verifica-site.sh ] && grep -q -x -F "$cel" "$W/r25.rg"; then continue; fi
    echo "sistem.tsv, „$cel”: e trecut ca chemat de $cine, dar $cine nu-l pomeneste" >> "$W/r25.p"
  done < "$W/r25.p.apel"
fi
# fiecare script se numeste in primele 3 randuri
while IFS= read -r f; do
  head -n 3 "$SCRIPT_DIR/$f" | grep -q -F "$(basename "$f")" || echo "scripts/$f nu se numeste in primele 3 randuri — antetul spune cine e" >> "$W/r25.p"
done < "$W/r25.disc"

# pas210: „teste = da” trebuie sa fie adevarat — scriptul e pomenit intr-un test t sau u
TG="$SCRIPT_DIR/teste-garda.sh"
nda=$(wc -l < "$W/r25.da" | tr -d ' ')
if [ "$nda" -gt 0 ]; then
  if [ ! -s "$TG" ]; then echo "lipseste scripts/teste-garda.sh — „teste = da” nu se poate verifica" >> "$W/r25.p"
  else
    grep -E '^(t|u) [TU][0-9]|^mut_[TU][0-9]' "$TG" > "$W/r25.tl"
    if [ ! -s "$W/r25.tl" ]; then echo "scripts/teste-garda.sh nu are niciun test t sau u citit — „teste = da” nu se poate verifica" >> "$W/r25.p"
    else
      while IFS= read -r s; do
        b=$(basename "$s")
        grep -q -F "$b" "$W/r25.tl" && continue
        case "$s" in
          reguli/[0-9][0-9]-*) n=$(echo "$b" | cut -c1-2)
            grep '^t ' "$W/r25.tl" | grep -q -F "[$n]" && continue ;;
        esac
        echo "sistem.tsv, „$s”: teste = da, dar niciun test t sau u din teste-garda.sh nu-l pomeneste (numele lui; pentru o regula mutata si [NN])" >> "$W/r25.p"
      done < "$W/r25.da"
    fi
  fi
fi
if [ -s "$W/r25.p" ]; then sort -u "$W/r25.p" | while IFS= read -r l; do problema "$l"; done
else ok "$(wc -l < "$W/r25.m" | tr -d ' ') scripturi in sistem.tsv, toate pe disc si toate numite in antet; $(wc -l < "$W/r25.reg" | tr -d ' ') registre, fiecare cu cel putin un cititor; apelantii il pomenesc pe cel chemat; $nda cu „teste = da”, fiecare pomenit intr-un test"; fi
if [ -s "$W/r25.nu" ]; then atentie "$(wc -l < "$W/r25.nu" | tr -d ' ') scripturi fara niciun test: $(sort "$W/r25.nu" | tr '\n' ' ' | sed 's/ $//')"; fi

# ── pas215: registrul regulilor si lectiilor (regula 7) ─────────────────────────────
RP="$SCRIPT_DIR/reguli-proiect.tsv"; CTX="$SCRIPT_DIR/../context-sesiune.html"; VS="$SCRIPT_DIR/verifica-site.sh"
: > "$W/r25.rp"; : > "$W/r25.ra"
if [ ! -s "$RP" ]; then echo "lipseste scripts/reguli-proiect.tsv (registrul regulilor si lectiilor) sau e gol" >> "$W/r25.rp"
elif [ ! -s "$CTX" ]; then echo "lipseste context-sesiune.html — regulile din registru nu au cu ce se confrunta" >> "$W/r25.rp"
else
  # sectiunile garzii: randurile „titlu N” din verifica-site.sh si regulile mutate din reguli.tsv
  { grep -E '^titlu [0-9]+ ' "$VS" 2>/dev/null | awk '{ print $2 }'
    grep -v '^#' "$SCRIPT_DIR/reguli/reguli.tsv" 2>/dev/null | cut -f1 | grep -E '^[0-9]+$'; } | sort -u > "$W/r25.sect"
  # testele: id-urile t/u si sectiunile [NN] din descrierea fiecarui rand t
  grep -E '^(t|u) [TU][0-9]+ ' "$TG" 2>/dev/null | awk '{ print $2 }' | sort -u > "$W/r25.tid"
  # doar din descriere (al doilea text intre ghilimele), nu din tipar: un tipar care contine [NN]
  # ar face secțiunea „testata” de chiar testul care o cauta (lectia veche 29; prins de T256)
  grep -E '^t T[0-9]+ ' "$TG" 2>/dev/null | awk -F'"' '{ print $4 }' | grep -oE '\[[0-9]+\]' | tr -d '[]' | sort -u > "$W/r25.tsect"
  # modurile garzii (--x) din linia de utilizare
  grep -oE -- '--[a-z]+' "$VS" 2>/dev/null | sort -u > "$W/r25.mod"
  cut -f1 "$W/r25.m" > "$W/r25.scr"
  # contextul (pas257): un singur strat, „REGULILE — cele 12”, pana la „CINE APLICA”
  awk -v O="$W/r25.ctx" '/^REGULILE — / { s = 1; h = 1; next } /^CINE APLIC/ { exit }
       s == 1 && /^ ?[0-9]+\. / { n++; printf "R%02d\n", $1 + 0 > O }
       END { printf "%d %d\n", h, n }' "$CTX" > "$W/r25.cnt"
  read -r chd cnr < "$W/r25.cnt"
  # santinela: antetul, si ceva sub el
  if [ "${chd:-0}" -ne 1 ] || [ "${cnr:-0}" -eq 0 ]; then
    echo "context-sesiune.html: nu gasesc regulile („REGULILE — cele 12”) — registrul nu se poate confrunta" >> "$W/r25.rp"
  else
    grep -v '^#' "$RP" | grep -v '^[[:space:]]*$' > "$W/r25.rr"
    # pas234a (gasirea 1 din auditul regulilor, 9 dec.): textul fiecarei reguli din context are
    # amprenta lui (cksum pe text, cu spatiile unificate, ca in amprente.tsv); registrul o tine in
    # coloana 8.  Un text schimbat in context fara ca randul din registru sa fie recitit = PROBLEMA:
    # registrul nu mai poate spune OK peste un text pe care nu-l mai descrie (R42, R43 pana in pas234a).
    LC_ALL=C awk '
      function inchide() { if (id != "") { gsub(/[ \t\r]+/, " ", tx); sub(/^ /, "", tx); sub(/ $/, "", tx); print id "\t" tx }
                           id = ""; tx = "" }
      /^REGULILE — / { inchide(); s = 1; next } /^CINE APLIC/ { inchide(); s = 0; exit }
      s == 1 && /^ ?[0-9]+\. / { inchide(); id = sprintf("R%02d", $1 + 0); sub(/^ /, "") }
      id != "" { tx = tx " " $0 }
      END { inchide() }' "$CTX" > "$W/r25.amt"
    while IFS="$(printf '\t')" read -r aid atx; do
      printf '%s\t%s\n' "$aid" "$(printf '%s' "$atx" | cksum | awk '{ print $1 "-" $2 }')"
    done < "$W/r25.amt" > "$W/r25.amp"
    # pas257: si invers — fiecare sectiune a garzii si fiecare script serveste o regula (regulile mutate, prin [NN])
    { sed 's/.*/G[&]/' "$W/r25.sect"; grep -v '^reguli/' "$W/r25.scr" | sed 's/^/U:/'; } > "$W/r25.tot"
    awk -F'\t' -v SF="$W/r25.sect" -v TF="$W/r25.tid" -v XF="$W/r25.tsect" -v MF="$W/r25.mod" -v AF="$W/r25.amp" \
        -v CF="$W/r25.scr" -v KF="$W/r25.ctx" -v IF="$W/r25.tot" -v P="$W/r25.rp" -v A="$W/r25.ra" '
      BEGIN { while ((getline l < SF) > 0) sect[l] = 1
              while ((getline l < TF) > 0) tid[l] = 1
              while ((getline l < XF) > 0) tsect[l] = 1
              while ((getline l < MF) > 0) mod[l] = 1
              while ((getline l < CF) > 0) scr[l] = 1
              while ((getline l < KF) > 0) ctx[l] = 1
              while ((getline l < AF) > 0) { split(l, x, "\t"); amp[x[1]] = x[2] }
              while ((getline l < IF) > 0) if (l != "") tot[l] = 1 }
      { n++; ord[n] = $1
        if (NF != 8) { print "reguli-proiect.tsv, randul „" $1 "”: " NF " coloane in loc de 8" > P; next }
        for (i = 1; i <= 8; i++) if ($i == "") { print "reguli-proiect.tsv, randul „" $1 "”: coloana " i " goala (pune -)" > P; next }
        # pas234a: amprenta textului din context (coloana 8)
        if ($8 !~ /^[0-9]+-[0-9]+$/) print "reguli-proiect.tsv, „" $1 "”: amprenta = „" $8 "” (cksum-lungime a textului din context, ca in amprente.tsv)" > P
        else if (!($1 in amp)) print "reguli-proiect.tsv, „" $1 "”: textul lui nu se gaseste in context-sesiune.html — amprenta nu se poate confrunta" > P
        else if ($8 != amp[$1]) print "reguli-proiect.tsv, „" $1 "”: textul din context-sesiune.html s-a schimbat (amprenta in registru " $8 ", in context " amp[$1] ") — randul se reciteste (titlul, cine aplica, testele, starea, nivelul) si amprenta se aduce la zi in acelasi patch" > P
        if ($1 in are) print "reguli-proiect.tsv: „" $1 "” de doua ori" > P
        are[$1] = 1; stare[$1] = $6
        # pas225 (F4, A2-A3): nivelul 0-5 din ordinea functionala
        if ($7 !~ /^[0-5]$/) print "reguli-proiect.tsv, „" $1 "”: nivel = „" $7 "” (0-5: arbitrul, securitatea, adevarul, coerenta, procesul, lista capitolului)" > P
        else nv[$1] = $7 + 0
        if ($1 !~ /^R[0-9][0-9]$/) { print "reguli-proiect.tsv: id-ul „" $1 "” nu are forma R01" > P; next }
        if ($2 != "regula") print "reguli-proiect.tsv, „" $1 "”: strat „" $2 "” in loc de „regula”" > P
        if (!($1 in ctx)) print "reguli-proiect.tsv: „" $1 "” nu e in context-sesiune.html (regula cu acest numar nu exista acolo)" > P
        m = split($4, x, " ")
        for (j = 1; j <= m; j++) { a = x[j]; numit[a] = 1
          if (a == "om") continue
          if (a ~ /^G\[[0-9]+\]$/) { s = a; gsub(/[^0-9]/, "", s); s = s + 0
            if (!(s in sect)) print "reguli-proiect.tsv, „" $1 "”: " a " — sectiunea [" s "] nu exista in garda" > P
            else if (!(s in tsect)) fara[s] = fara[s] " " $1
            continue }
          if (a ~ /^U:/) { u = substr(a, 3)
            if (u ~ /^--/) { if (!(u in mod)) print "reguli-proiect.tsv, „" $1 "”: " a " — garda nu are modul " u > P }
            else if (!(u in scr)) print "reguli-proiect.tsv, „" $1 "”: " a " — " u " nu e un script din sistem.tsv" > P
            continue }
          print "reguli-proiect.tsv, „" $1 "”: aplica = „" a "” (G[NN], U:x sau om)" > P }
        if ($5 != "-") { m = split($5, x, " ")
          for (j = 1; j <= m; j++) if (!(x[j] in tid)) print "reguli-proiect.tsv, „" $1 "”: testul " x[j] " nu exista in teste-garda.sh" > P }
        if ($6 != "vie" && $6 != "istorie" && $6 !~ /^(trimite|suspendata):R[0-9][0-9]$/) print "reguli-proiect.tsv, „" $1 "”: stare = „" $6 "” (vie, istorie, trimite:ID sau suspendata:ID)" > P }
      END { if (n == 0) { print "reguli-proiect.tsv nu are niciun rand — regulile nu se pot verifica" > P; exit }
            for (i = 1; i <= n; i++) { id = ord[i]
              if (stare[id] ~ /^trimite:/) { t = substr(stare[id], 9); if (!(t in are)) print "reguli-proiect.tsv, „" id "”: trimite spre „" t "”, care nu exista" > P
                else if ((id in nv) && (t in nv) && nv[id] < nv[t]) print "reguli-proiect.tsv, „" id "” (nivelul " nv[id] ") trimite spre „" t "” (nivelul " nv[t] "): o regula de sus nu se sprijina pe una de jos (la ciocnire castiga nivelul de sus)" > P }
              if (stare[id] ~ /^suspendata:/) { t = substr(stare[id], 12); if (!(t in are)) print "reguli-proiect.tsv, „" id "”: suspendata de „" t "”, care nu exista" > P
                else if ((id in nv) && (t in nv) && nv[t] > nv[id]) print "reguli-proiect.tsv, „" id "” (nivelul " nv[id] ") e suspendata de „" t "” (nivelul " nv[t] "): o regula de jos nu o poate opri pe una de sus" > P } }
            for (c in ctx) if (!(c in are)) print "regula " (substr(c, 2) + 0) " din context-sesiune.html nu are rand in reguli-proiect.tsv" > P
            for (c in tot) { nt++; if (!(c in numit)) print c " nu serveste nicio regula din reguli-proiect.tsv — orice sectiune a garzii si orice script raspunde unei reguli" > P }
            printf "%d %d\n", n, nt > (P ".n")
            for (i = 1; i <= 99; i++) if (i in fara) { lst = lst sep "[" i "] (numita la:" fara[i] ")"; sep = ", " }
            if (lst != "") print lst > A }' "$W/r25.rr" \
      || echo "[25] citirea lui reguli-proiect.tsv s-a oprit cu eroare (awk) — registrul nu e verificat" >> "$W/r25.rp"
  fi
fi
if [ -s "$W/r25.rp" ]; then sort -u "$W/r25.rp" | while IFS= read -r l; do problema "$l"; done
else read -r rn rt < "$W/r25.rp.n"
  ok "reguli-proiect.tsv: $rn reguli, aceleasi ca in context-sesiune.html, fiecare cu amprenta textului ei; si invers: toate cele $rt sectiuni ale garzii si scripturi servesc o regula (pas257)"
  if [ -s "$W/r25.ra" ]; then atentie "sectiuni ale garzii numite in reguli-proiect.tsv fara niciun test t in suita (regula 7): $(cat "$W/r25.ra")"; fi
fi

# ── pas257: regulile vechi, numerele din scripturi si cuvintele registrelor ─────────
RV="$SCRIPT_DIR/reguli-vechi.tsv"; LB="$SCRIPT_DIR/limba.tsv"; : > "$W/r25.l"
if [ ! -s "$RV" ] || [ ! -s "$LB" ]; then echo "lipseste scripts/reguli-vechi.tsv sau scripts/limba.tsv" >> "$W/r25.l"
else
  # (1) fiecare din cele 86 are un loc care exista
  { cat "$W/r25.ctx" 2>/dev/null; sed 's/.*/G[&]/' "$W/r25.sect" 2>/dev/null; } > "$W/r25.loc"
  grep -v '^#' "$RV" | awk -F'\t' -v L="$W/r25.loc" '
    BEGIN { while ((getline l < L) > 0) loc[l] = 1 }
    NF != 5 || $1 !~ /^[PMRL][0-9][0-9]$/ || ($1 in are) { print "reguli-vechi.tsv, randul „" $1 "”: stricat sau de doua ori"; next }
    { n++; are[$1] = 1
      if ($3 !~ /^(uneste|masina|ghid|arhiva)$/) print "reguli-vechi.tsv, „" $1 "”: soarta „" $3 "” (uneste, masina, ghid, arhiva)"
      if ($3 == "uneste" && !($4 in loc)) print "reguli-vechi.tsv, „" $1 "”: s-a unit cu „" $4 "”, care nu e una din regulile de azi"
      if ($3 == "masina" && $4 != "suita") { k = split($4, x, " "); for (i = 1; i <= k; i++) if (!(x[i] in loc)) print "reguli-vechi.tsv, „" $1 "”: " x[i] " nu e o sectiune a garzii" } }
    END { if (n != 86) print "reguli-vechi.tsv: " n + 0 " randuri in loc de 86 — o regula veche nu dispare in tacere" }' >> "$W/r25.l"
  # (2) un script sau statusul care spune „regula N” vorbeste despre regulile de azi; altfel scrie „regula veche N”
  ( cd "$SCRIPT_DIR" && for f in *.sh *.awk *.py reguli/*.sh hooks/* ../status-proiect.html ../context-sesiune.html ../ghid-github-norgedan.html; do [ -f "$f" ] || continue
      awk -v F="$f" -v M="$(wc -l < "$W/r25.ctx" | tr -d ' ')" '
        { t = $0; if (t ~ /^regula [0-9]+$/ || t ~ /^(t|u) [TU][0-9]/) next   # chemarea unei reguli mutate; testele citeaza iesirea
          while (match(t, /([Rr]egul(a|ii|ile)|[Ll]ec[^ ]*i(a|ei|ile)) [0-9]+/)) {
            x = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH); n = x; sub(/^.* /, "", n)
            if (x ~ /^[Ll]ec/ || n + 0 > M || n + 0 < 1) { print F ", randul " NR ": „" x "” nu e una din cele " M " reguli — numarul de azi sau „regula veche N” (reguli-vechi.tsv)"; next } } }' "$f"
    done ) >> "$W/r25.l"
  # (3) registrele folosesc doar cuvintele din limba.tsv, iar fiecare cuvant de acolo e folosit
  grep -v '^#' "$LB" | awk -F'\t' 'NF != 4 { print "P\tlimba.tsv, randul „" $1 " " $2 "”: " NF " coloane in loc de 4"; next }
    ($1 "\t" $2) in are { print "P\tlimba.tsv: „" $2 "” de doua ori in grupul " $1 } { are[$1 "\t" $2] = 1
      if (($1 in u) && u[$1] != $4) print "P\tlimba.tsv, grupul " $1 ": „unde” difera intre randuri"
      u[$1] = $4 } END { for (g in u) print "G\t" g "\t" u[g] }' > "$W/r25.lg"
  sed -n 's/^P	//p' "$W/r25.lg" >> "$W/r25.l"
  sed -n 's/^G	//p' "$W/r25.lg" | sort > "$W/r25.lu"
  nl=0
  while IFS="$(printf '\t')" read -r g un; do
    grep -v '^#' "$LB" | awk -F'\t' -v g="$g" '$1 == g { print $2 }' | sort -u > "$W/r25.lc"; : > "$W/r25.lf"
    for x in $un; do
      f=${x%:*}; k=${x##*:}; gasit=
      for p in "$SCRIPT_DIR"/$f; do [ -f "$p" ] || continue; gasit=1
        grep -v '^#' "$p" | grep -v '^[[:space:]]*$' | cut -f"$k" >> "$W/r25.lf"; done
      [ -n "$gasit" ] || echo "limba.tsv, grupul $g: registrul „$f” nu exista" >> "$W/r25.l"
    done
    sort -u "$W/r25.lf" > "$W/r25.ls"; nl=$((nl + $(wc -l < "$W/r25.lc")))
    comm -13 "$W/r25.lc" "$W/r25.ls" | while IFS= read -r c; do echo "cuvantul „$c” e folosit ($un), dar nu e in limba.tsv, grupul $g" ; done >> "$W/r25.l"
    # pas261: un cuvant de asteptare („propus”) poate lipsi: inseamna ca nimic nu mai asteapta
    grep -v '^#' "$LB" | awk -F'\t' -v g="$g" '$1 == g && $3 !~ /asteapta/ { print $2 }' | sort -u > "$W/r25.lc2"
    comm -23 "$W/r25.lc2" "$W/r25.ls" | while IFS= read -r c; do echo "limba.tsv, grupul $g: cuvantul „$c” nu e folosit de nimeni ($un)" ; done >> "$W/r25.l"
  done < "$W/r25.lu"
fi
if [ -s "$W/r25.l" ]; then sort -u "$W/r25.l" | while IFS= read -r l; do problema "$l"; done
else ok "aceeasi limba: cele 86 de reguli vechi au fiecare un loc de azi; scripturile si statusul numesc doar regulile de azi; $nl cuvinte in $(wc -l < "$W/r25.lu" | tr -d ' ') grupuri, aceleasi in limba.tsv si in registre (pas257)"; fi

# ── pas225 (F4, punctul B16): lista de control a structurii, ca registru ─────────────
# scripts/tinta.tsv: fiecare punct cu pasul si starea lui; FACUT cu pasul numit; cand F11
# (auditul de inchidere) e FACUT, niciun punct nu mai poate ramane DE_FACUT sau DESCHIS.
TT="$SCRIPT_DIR/tinta.tsv"; : > "$W/r25.tt"
if [ ! -s "$TT" ]; then echo "lipseste scripts/tinta.tsv (lista de control a structurii) sau e gol" >> "$W/r25.tt"
else
  grep -v '^#' "$TT" | grep -v '^[[:space:]]*$' | awk -F'\t' -v P="$W/r25.tt" '
    # pas234a: a > t pe oricare componenta (cifrele „18/1” se compara bucata cu bucata)
    function peste(a, t,   na, nt, x, y, i) { na = split(a, x, "/"); nt = split(t, y, "/")
      for (i = 1; i <= na; i++) if (x[i] + 0 > y[i] + 0) return 1
      return 0 }
    { n++
      if (NF != 9) { print "tinta.tsv, randul „" $1 "”: " NF " coloane in loc de 9" > P; next }
      for (i = 1; i <= 9; i++) if ($i == "") { print "tinta.tsv, randul „" $1 "”: coloana " i " goala (pune -)" > P; next }
      if ($1 in are) print "tinta.tsv: „" $1 "” de doua ori" > P
      are[$1] = 1; print $1 > (P ".ids")
      if ($1 !~ /^(A[0-9]+|B[0-9]+|C[0-9]+|V[0-9]+|F11)$/) print "tinta.tsv: id-ul „" $1 "” nu are forma A1, B1, C1, V1 sau F11" > P
      if ($3 !~ /^(F[1-9]|F1[01]|propriu|capitol|om|-)$/) print "tinta.tsv, „" $1 "”: pas = „" $3 "” (F1-F11, propriu, capitol, om sau -)" > P
      if ($4 !~ /^(SCRIS|DE_FACUT|FACUT|SE_APLICA|DESCHIS|ACCEPTAT|UNIT)$/) { print "tinta.tsv, „" $1 "”: stare = „" $4 "” (SCRIS, DE_FACUT, FACUT, SE_APLICA, DESCHIS, ACCEPTAT, UNIT)" > P; next }
      st[$4]++
      if ($4 == "DE_FACUT" && $3 == "-") print "tinta.tsv, „" $1 "”: DE_FACUT fara pas — fiecare punct deschis are pasul lui" > P
      if ($4 == "FACUT" && $5 !~ /pas[0-9]+/) print "tinta.tsv, „" $1 "”: FACUT fara pasul numit in nota (pasNNN) — facut inseamna dovedit" > P
      if ($4 == "ACCEPTAT" && $5 == "-") print "tinta.tsv, „" $1 "”: ACCEPTAT fara motiv in nota — acceptat inseamna cu motiv scris" > P
      if ($9 !~ /^(Grav|Mediu|Usor|-)$/) print "tinta.tsv, „" $1 "”: gravitate = „" $9 "” (Grav, Mediu, Usor sau -)" > P
      else if (($4 == "DE_FACUT" || $4 == "DESCHIS") && $9 == "-") print "tinta.tsv, „" $1 "”: deschis fara gravitate (Grav, Mediu, Usor) — ordinea se citeste dupa gravitate (regula 11)" > P
      else if ($4 == "DE_FACUT" || $4 == "DESCHIS") gr[$9]++
      if ($1 ~ /^V/) {
        for (i = 6; i <= 8; i++) if ($i !~ /^[0-9]+(\/[0-9]+)?$/) print "tinta.tsv, „" $1 "”: " (i == 6 ? "pornire" : (i == 7 ? "acum" : "tinta")) " = „" $i "” (o cifra, sau doua cu /)" > P
        if ($1 ~ /^V([1-6]|1[01])$/ && $4 != "ACCEPTAT" && $7 ~ /^[0-9]/ && $8 ~ /^[0-9]/ && peste($7, $8)) vp = vp " " $1 " (acum " $7 ", tinta " $8 ")"
      } else if ($6 != "-" || $7 != "-" || $8 != "-") print "tinta.tsv, „" $1 "”: pornire, acum si tinta doar la randurile V (aici pune -)" > P
      if ($1 == "F11") f11 = $4
      if ($4 == "DE_FACUT" || $4 == "DESCHIS" || ($4 == "UNIT" && $1 != "F11")) desc = desc " " $1 }
    END { if (n == 0) { print "tinta.tsv nu are niciun punct" > P; exit }
          if (!("F11" in are)) print "tinta.tsv: lipseste randul F11 (auditul de inchidere)" > P
          for (i = 1; i <= 11; i++) if (i != 7 && i != 8 && i != 9 && !(("V" i) in are)) print "tinta.tsv: lipseste randul V" i " (cifra coerentei, conditie a lui F11)" > P
          if (f11 == "FACUT" && desc != "") print "tinta.tsv: F11 e FACUT, dar raman deschise:" desc > P
          if (f11 == "FACUT" && vp != "") print "tinta.tsv: F11 e FACUT, dar cifrele coerentei nu sunt la tinta:" vp > P
          printf "%d %d %d %d %d %d %d %d %d %d\n", n, st["FACUT"], st["DE_FACUT"], st["SCRIS"], st["SE_APLICA"], st["DESCHIS"], st["ACCEPTAT"], gr["Grav"], gr["Mediu"], gr["Usor"] > (P ".n") }' \
    || echo "[25] citirea lui tinta.tsv s-a oprit cu eroare (awk) — lista de control nu e verificata" >> "$W/r25.tt"
fi
if [ -s "$W/r25.tt" ]; then sort -u "$W/r25.tt" | while IFS= read -r l; do problema "$l"; done
else read -r tn tf td ts ta tq tc gg gm gu < "$W/r25.tt.n"
  ok "tinta.tsv: $tn puncte in lista de control — FACUT $tf, DE_FACUT $td, SCRIS $ts, SE_APLICA $ta, DESCHIS $tq, ACCEPTAT $tc; deschise dupa gravitate: Grav $gg, Mediu $gm, Usor $gu; fiecare punct deschis are pasul si gravitatea lui, cifrele V sunt cifre"
fi
# pas269 (P14-P16, P18): fisa pasului, casa lectiilor si registrele structurii, care nu mai scad pe tacute (pas.py).
# Auditul din 31 dec. 2026: 8 din 10 greseli puse in structura treceau.
python3 -I -B "$SCRIPT_DIR/pas.py" --verifica > "$W/r25.pas" 2>&1
if [ "$(tail -n 1 "$W/r25.pas")" = "  GATA" ]; then
  sed '$d' "$W/r25.pas" | while IFS= read -r l; do
    case "$l" in "  PROBLEMA "*) problema "${l#  PROBLEMA }" ;; "  OK       "*) ok "${l#  OK       }" ;; "  ATENTIE  "*) atentie "${l#  ATENTIE  }" ;; esac
  done
elif grep -q '^  PROBLEMA ' "$W/r25.pas"; then grep '^  PROBLEMA ' "$W/r25.pas" | while IFS= read -r l; do problema "${l#  PROBLEMA }"; done
else problema "[25] pas.py nu a putut verifica structura: $(tail -n 1 "$W/r25.pas")"; fi
# pas234b (B20, 10 dec.): status 3a e o fereastra spre tinta.tsv, nu o a doua lista: fiecare
# punct din 3a (de la „<h2>3a.” pana la „<h2>3b.”) incepe cu id-ul lui, <li><strong>ID</strong>
# sau <li><strong>ID, ID</strong>, iar fiecare id exista in tinta.tsv.  Gravitatea si ordinea
# se citesc din tinta.tsv; eticheta din textul punctului e cea de la data lui.
# pas268 (Z6): 3a nu se mai scrie de mana; stare.py o scrie din tinta.tsv, iar aici se compara intreaga.
ST="$SCRIPT_DIR/../status-proiect.html"; : > "$W/r25.3a"
sto=$(python3 -I -B "$SCRIPT_DIR/stare.py" --verifica 2>&1); str=$?
case "$str:$sto" in
  "0:OK "*) ok "${sto#OK }" ;;
  *"PROBLEMA "*) problema "${sto#PROBLEMA }" ;;
  *) problema "[25] stare.py nu a putut verifica status 3a: $sto" ;;
esac
if [ ! -s "$ST" ]; then echo "lipseste status-proiect.html — punctele din 3a nu se pot confrunta cu tinta.tsv" >> "$W/r25.3a"
elif [ ! -s "$W/r25.tt.ids" ]; then echo "status 3a: tinta.tsv n-a dat niciun id — punctele din 3a nu se pot confrunta" >> "$W/r25.3a"
else
  awk -v P="$W/r25.3a" -v I="$W/r25.tt.ids" '
    BEGIN { while ((getline x < I) > 0) are[x] = 1; close(I) }
    /^<h2>3a\./ { in3a = 1; h = 1; next }
    /^<h2>3b\./ { in3a = 0 }
    in3a && /^<li>/ { n++
      if (substr($0, 1, 12) != "<li><strong>" || index($0, "</strong>") == 0) { print "status 3a, randul " NR ": punctul nu incepe cu id-ul lui din tinta.tsv (<li><strong>ID</strong>) — " substr($0, 1, 70) > P; next }
      lista = substr($0, 13, index($0, "</strong>") - 13)
      if (lista !~ /^([ABCV][0-9]+|F11)(, ([ABCV][0-9]+|F11))*$/) { print "status 3a, randul " NR ": punctul nu incepe cu id-ul lui din tinta.tsv (<li><strong>ID</strong>) — " substr($0, 1, 70) > P; next }
      k = split(lista, id, ", ")
      for (i = 1; i <= k; i++) if (!(id[i] in are)) print "status 3a, randul " NR ": id-ul „" id[i] "” nu exista in tinta.tsv" > P }
    END { if (!h) print "status-proiect.html: nu gasesc sectiunea 3a (<h2>3a.)" > P
          printf "%d\n", n > (P ".n") }' "$ST" \
    || echo "[25] citirea lui status 3a s-a oprit cu eroare (awk) — punctele nu sunt confruntate" >> "$W/r25.3a"
fi
if [ -s "$W/r25.3a" ]; then sort -u "$W/r25.3a" | while IFS= read -r l; do problema "$l"; done
else read -r sn < "$W/r25.3a.n"
  ok "status 3a: $sn puncte, fiecare cu id-ul lui din tinta.tsv (ordinea si gravitatea: in tinta.tsv)"
fi
