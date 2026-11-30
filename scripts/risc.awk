# risc.awk — riscul unui capitol: cate cifre si cate superlative (pas211).
# Mutat din verifica-site.sh ([19], din pas67), cu definitia neschimbata; il folosesc si
# lentilele (capitol.sh), ca un capitol sa aiba acelasi risc in garda si in lentila.
#   cifra      = grup de cifre, fara anii singuri (1000-2099) si fara cap:vers
#   superlativ = tiparele de mai jos (RO si NO), cautate in textul trecut la litere mici
# Intrare (TAB): doc lang poz titlu text   (textul din textcap.awk)
# Iesire  (TAB): doc lang poz cifre superlative titlu
# Rulat cu LC_ALL=C.
BEGIN { SUPERL_IMPLICIT = "cel mai |cea mai |cei mai |cele mai |fără precedent|singurul |singura |unicul |unica |record |den største|det største|de største|høyeste|laveste|eneste |uten sidestykke|rekord" }
BEGIN { FS = "\t"; if (SP == "") SP = SUPERL_IMPLICIT; nr = split(SP, sp, "|") }
{
  t = $5; c = 0; s = t
  while (match(s, /[0-9]+([.,][0-9]+)*/)) {
    tok = substr(s, RSTART, RLENGTH); pre = (RSTART > 1) ? substr(s, RSTART - 1, 1) : " "
    post = substr(s, RSTART + RLENGTH, 1); s = substr(s, RSTART + RLENGTH)
    if (pre == ":" || post == ":") continue
    if (tok ~ /^(1[0-9]|20)[0-9][0-9]$/) continue
    c++
  }
  sup = 0; low = tolower(t)
  for (i = 1; i <= nr; i++) { u = low; while ((k = index(u, sp[i])) > 0) { sup++; u = substr(u, k + length(sp[i])) } }
  print $1 "\t" $2 "\t" $3 "\t" c "\t" sup "\t" $4
}
