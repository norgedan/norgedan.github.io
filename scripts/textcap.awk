# textcap.awk — textul fiecarui capitol, asa cum il amprenteaza garda (pas211).
# Mutat din verifica-site.sh ([18] amprentele capitolelor verificate, [19] riscul), cu
# codul neschimbat; il folosesc si lentilele (capitol.sh), ca riscul sa fie numarat la fel.
# Capitol = de la un <h2> la urmatorul (ultimul: pana la <footer, </main> sau </body>);
# afara: comentarii, script, style, randul de tema (nd-tema), semnul de dovada (nd-dov);
# tag-urile devin spatii.  Iesire, un rand pe capitol:  pozitie TAB titlu TAB text
# Rulat cu LC_ALL=C.  Pozitiile si titlurile sunt aceleasi ca in capitole.awk (pas211:
# masurat pe cele 397 de capitole RO si NO); textul nu e acelasi (vezi status 3a, pas211).
function curata(t) {
  gsub(/<[^>]*>/, " ", t); gsub(/&nbsp;/, " ", t); gsub(/\302\240/, " ", t)
  gsub(/[ \t\r\n]+/, " ", t); sub(/^ /, "", t); sub(/ $/, "", t)
  return t
}
function scoate(s, a, b,   out, i, j) {
  out = ""
  while ((i = index(s, a)) > 0) {
    out = out substr(s, 1, i - 1); s = substr(s, i)
    j = index(s, b); if (j == 0) { s = ""; break }
    s = substr(s, j + length(b))
  }
  return out s
}
BEGIN { RS = "\001" }
{
  s = scoate($0, "<!--", "-->"); s = scoate(s, "<script", "</script>"); s = scoate(s, "<style", "</style>")
  # pas123: randul de tema e navigare, nu afirmatie — nu intra in amprenta.  Doar forma
  # exacta <p class="nd-tema">; ce contine il verifica [23] L9 (doar legaturi spre case)
  s = scoate(s, "<p class=\"nd-tema\"", "</p>")
  # pas130: semnul de dovada (<a class="nd-dov">↗</a>) e navigare spre dovezi.html, nu
  # text; nu intra in amprenta.  Perechea marcaj–semn o verifica [13].
  s = scoate(s, "<a class=\"nd-dov\"", "</a>")
  n = 0
  while ((i = index(s, "<h2")) > 0) {
    s = substr(s, i + 3); n++
    j = index(s, "<h2"); if (j == 0) j = length(s) + 1
    c = substr(s, 1, j - 1)
    if (index(s, "<h2") == 0) {
      e = length(c) + 1
      split("<footer </main> </body>", z, " ")
      for (k = 1; k <= 3; k++) { p = index(c, z[k]); if (p > 0 && p < e) e = p }
      c = substr(c, 1, e - 1)
    }
    g = index(c, ">"); h = index(c, "</h2>")
    tit = (g > 0 && h > g) ? curata(substr(c, g + 1, h - g - 1)) : "?"
    print n "\t" tit "\t" curata("<h2" c)
  }
}
