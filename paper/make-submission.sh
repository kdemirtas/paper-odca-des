#!/bin/bash
# The journal build of the manuscript and the LaTeX source package for the journal's submission
# system: the manuscript with figure paths made flat (Editorial Manager puts every uploaded file
# in one folder), the figures it includes, the class, the bibliography style, references.bib and
# the .bbl, the Highlights file, and the supplementary material (built after the manuscript in
# the same folder, so that its references carry the manuscript's numbers). The package is
# compiled on its own in a clean folder and held to the manuscript's gate before the PDFs and
# the zip are written.
#   ./make-submission.sh
# Writes journal/paper-odca-des.pdf and journal/paper-odca-des-supplement.pdf (tracked) and,
# beside them and gitignored, journal/submission/ and journal/submission.zip.
set -euo pipefail
cd "$(dirname "$0")"

journal=physa
src=paper-odca-des_${journal}.tex
supplement=supplement_${journal}.tex
name=paper-odca-des
out=journal/submission
rm -rf "$out" "$out.zip"
mkdir -p "$out"

for f in "$src" "$supplement"; do sed 's#{\.\./figures/#{#g' "$f" > "$out/$f"; done
grep -ho '\\includegraphics\[[^]]*\]{[^}]*}' "$out/$src" "$out/$supplement" | sed 's/.*{\(.*\)}/\1/' | sort -u |
    while read -r figure; do cp "../figures/$figure" "$out/"; done
style=$(sed -n 's/^\\bibliographystyle{\(.*\)}/\1/p' "$src")
cp elsarticle.cls "$style.bst" references.bib "$out/"
[ -f "highlights_${journal}.txt" ] && cp "highlights_${journal}.txt" "$out/"

stem=${src%.tex}
supstem=${supplement%.tex}
(
    cd "$out"
    pdflatex -interaction=nonstopmode "$stem" >/dev/null || true
    bibtex "$stem" >/dev/null
    pdflatex -interaction=nonstopmode "$stem" >/dev/null || true
    pdflatex -interaction=nonstopmode "$stem" >/dev/null || true
    pdflatex -interaction=nonstopmode "$supstem" >/dev/null || true
    pdflatex -interaction=nonstopmode "$supstem" >/dev/null || true
)

# the gate, for the manuscript and the supplement alike
gate() {
    local label=$1 log=$2 pdf=$3
    local errors undefined missing overfull pages
    errors=$(grep -c '^!' "$log" || true)
    undefined=$(grep -c 'undefined' "$log" || true)
    missing=$(grep -c 'File .* not found' "$log" || true)
    overfull=$({ grep 'Overfull \\hbox' "$log" || true; } | awk -F'[()]' '{split($2, a, "pt"); if (a[1] + 0 > 10) n++} END {print n + 0}')
    pages=$(pdfinfo "$pdf" | awk '/^Pages/ {print $2}')
    echo "$label: $pages pages, $errors errors, $undefined undefined, $missing missing files, $overfull overfull box(es) over 10pt"
    if [ "$errors" -ne 0 ] || [ "$undefined" -ne 0 ] || [ "$missing" -ne 0 ] || [ "$overfull" -ne 0 ]; then
        echo "FAILED: $label does not compile clean on its own"; exit 1
    fi
}
gate journal "$out/$stem.log" "$out/$stem.pdf"
gate supplement "$out/$supstem.log" "$out/$supstem.pdf"

cp "$out/$stem.pdf" "journal/$name.pdf"
cp "$out/$supstem.pdf" "journal/$name-supplement.pdf"
echo "journal/$name.pdf: the journal-format manuscript"
echo "journal/$name-supplement.pdf: the supplementary material"

# the .bbl stays in the package so the system need not run BibTeX; the build products go
rm -f "$out"/*.aux "$out"/*.log "$out"/*.out "$out"/*.blg "$out"/*.spl
(cd "$out" && zip -q -r "../submission.zip" .)
echo "$out.zip: $(ls "$out" | wc -l) files"
