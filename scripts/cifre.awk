# cifre.awk (pas245, C95) — cititorul comun al cifrelor: aceeasi cifra, oricum ar fi scrisa.
#
# Foloseste:  regula [20] (cifra din textul marcat fata de citatul sursei; efecte.tsv fata de
# afirmatie).  Chemare:  awk -f scripts/cifre.awk -f program.awk ...   (LC_ALL=C)
#   cifre(s, A)         goleste A si pune in el fiecare cifra din s, normalizata
#   cifre_citat(s, A)   la fel, dar pentru citat: ADAUGA in A, si cu cifrele scrise in cuvinte
# Normalizare:  1.701 = 1,701 = 1 701 = 1701;  43,8 = 43.8;  0,125 ramane zecimala.
# Nu se iau: anii (1900-2099, fara separator) si cifra lipita de o litera (G7, m2).
# POSIX awk, fara extensii GNU.
function cf_curat(s) {
  gsub(/&#[0-9]+;/, " ", s); gsub(/&[a-z]+;/, " ", s)
  gsub(/\302\240/, " ", s); gsub(/\342\200\257/, " ", s); gsub(/\342\200\211/, " ", s)
  return s
}
# o bucata „1.694.757” / „43,8” -> forma unica
function cf_norm(t,   n, p, i, o, sep) {
  while (t ~ /[.,]$/) t = substr(t, 1, length(t) - 1)
  n = split(t, p, /[.,]/); o = p[1]
  for (i = 2; i <= n; i++) {
    sep = (length(p[i]) == 3 && length(p[i - 1]) <= 3 && p[1] !~ /^0/) ? "" : "."
    o = o sep p[i]
  }
  if (o ~ /\./) { sub(/0+$/, "", o); sub(/\.$/, "", o) }
  return o
}
function cf_ia(s, A,   t, r, inainte, nou) {
  s = cf_curat(s)
  while (match(s, /(^|[^0-9.,])[0-9][0-9]?[0-9]?( [0-9][0-9][0-9])+($|[^0-9])/)) {
    t = substr(s, RSTART, RLENGTH); nou = t; r = substr(t, length(t)); if (r ~ /[0-9]/) r = ""
    nou = substr(t, 1, 1) ~ /[0-9]/ ? "" : substr(t, 1, 1)
    t = substr(t, length(nou) + 1, length(t) - length(nou) - length(r)); gsub(/ /, "", t)
    # anul scris dupa o cifra mica („24 februarie 2022”) nu ajunge aici: e de 4 cifre
    s = substr(s, 1, RSTART - 1) nou "\001" t r substr(s, RSTART + RLENGTH)
  }
  inainte = " "
  while (match(s, /\001?[0-9][0-9.,]*/)) {
    if (RSTART > 1) inainte = substr(s, RSTART - 1, 1)
    t = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
    r = (substr(t, 1, 1) == "\001"); if (r) t = substr(t, 2)
    if (inainte ~ /[A-Za-z]/) { inainte = " "; continue }
    inainte = " "
    while (t ~ /[.,]$/) t = substr(t, 1, length(t) - 1)
    if (!r && t ~ /^(19|20)[0-9][0-9]$/) continue
    A[cf_norm(t)] = 1
  }
}
function cifre(s, A,   k) { for (k in A) delete A[k]; cf_ia(s, A) }
function cf_dictionar(   n, i, a, l, w) {
  # engleza, norvegiana, romana: 2-19 si zecile.  Lipsesc dinadins („-”) cuvintele care in alta
  # limba inseamna altceva: „to” (norv. 2, engl. „la”), „fire” (4 / foc), „en”, „ni”, „ti”, „opt”
  # (rom. 8 / engl.), „one” (pronume): ar fi aprobat aproape orice cifra mica.
  w = "- two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen"
  w = w "|- - tre - fem seks sju \303\245tte - - elleve tolv tretten fjorten femten seksten sytten atten nitten"
  w = w "|- doi trei patru cinci \310\231ase \310\231apte - nou\304\203 zece unsprezece doisprezece treisprezece paisprezece cincisprezece \310\231aisprezece \310\231aptesprezece optsprezece nou\304\203sprezece"
  n = split(w, l, "|"); for (i = 1; i <= n; i++) { a = split(l[i], CF_T, " "); for (w = 1; w <= a; w++) if (CF_T[w] != "-") CF_W[CF_T[w]] = w }
  CF_W["dou\304\203"] = 2
  w = "twenty thirty forty fifty sixty seventy eighty ninety|tjue tretti f\303\270rti femti seksti sytti \303\245tti nitti"
  n = split(w, l, "|"); for (i = 1; i <= n; i++) { a = split(l[i], CF_T, " "); for (w = 1; w <= a; w++) CF_Z[CF_T[w]] = (w + 1) * 10 }
  CF_GATA = 1
}
function cifre_citat(s, A,   n, p, i, u) {
  if (!CF_GATA) cf_dictionar()
  cf_ia(s, A)
  s = tolower(cf_curat(s)); gsub(/[-.,;:()"!?\/]/, " ", s); gsub(/\302\253|\302\273/, " ", s)
  n = split(s, p, " ")
  for (i = 1; i <= n; i++) {
    u = 0
    if (p[i] in CF_Z) { u = CF_Z[p[i]]; A[u] = 1; if ((p[i + 1] in CF_W) && CF_W[p[i + 1]] < 10) A[u + CF_W[p[i + 1]]] = 1 }
    else if (p[i] in CF_W) A[CF_W[p[i]]] = 1
  }
}
