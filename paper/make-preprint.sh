#!/bin/bash
# The preprint (Zenodo) version of the manuscript: the same text, set without the "Preprint
# submitted to <journal>" footer, with its supplementary material built beside it.
# preprint/paper-odca-des.pdf and preprint/paper-odca-des-supplement.pdf are the files to
# upload to the Zenodo record. They are built from a flat self-contained source tree (the .tex
# files, the .bbl, the class, the bibliography style and the figures they include), kept in
# preprint/source/ and packed as preprint/paper-odca-des.tar.gz for a server that builds from
# source.
#   ./make-preprint.sh
# Writes the two PDFs (tracked) and, beside them and gitignored, preprint/source/ and
# preprint/paper-odca-des.tar.gz.
set -euo pipefail
cd "$(dirname "$0")"

src=paper-odca-des_physa.tex
supplement=supplement_physa.tex
stem=paper-odca-des
supstem=supplement
out=preprint/source
rm -rf "$out" "preprint/$stem.tar.gz"
mkdir -p "$out"

grep -q '^\\documentclass\[preprint,number\]{elsarticle}' "$src" || { echo "class line moved"; exit 1; }
sed -e 's#^\\documentclass\[preprint,number\]{elsarticle}#\\documentclass[preprint,number,nopreprintline]{elsarticle}#' \
    -e 's#{\.\./figures/#{#g' "$src" > "$out/$stem.tex"
# the supplement reads the manuscript's .aux, which here carries the preprint's file name
sed -e "s#\\\\externaldocument\[M-\]{${src%.tex}}#\\\\externaldocument[M-]{$stem}#" \
    -e 's#{\.\./figures/#{#g' "$supplement" > "$out/$supstem.tex"
grep -ho '\\includegraphics\[[^]]*\]{[^}]*}' "$out/$stem.tex" "$out/$supstem.tex" | sed 's/.*{\(.*\)}/\1/' | sort -u |
    while read -r figure; do cp "../figures/$figure" "$out/"; done
style=$(sed -n 's/^\\bibliographystyle{\(.*\)}/\1/p' "$src")
cp elsarticle.cls "$style.bst" references.bib "$out/"

(
    cd "$out"
    pdflatex -interaction=nonstopmode "$stem" >/dev/null || true
    bibtex "$stem" >/dev/null
    pdflatex -interaction=nonstopmode "$stem" >/dev/null || true
    pdflatex -interaction=nonstopmode "$stem" >/dev/null || true
    pdflatex -interaction=nonstopmode "$supstem" >/dev/null || true
    pdflatex -interaction=nonstopmode "$supstem" >/dev/null || true
)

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
gate preprint "$out/$stem.log" "$out/$stem.pdf"
gate "preprint supplement" "$out/$supstem.log" "$out/$supstem.pdf"

cp "$out/$stem.pdf" "preprint/$stem.pdf"
cp "$out/$supstem.pdf" "preprint/$stem-supplement.pdf"
echo "preprint/$stem.pdf and preprint/$stem-supplement.pdf: the files for the Zenodo record"

# a source build reads the .bbl; references.bib and the build products stay out of the archive
rm -f "$out"/*.aux "$out"/*.log "$out"/*.out "$out"/*.blg "$out"/*.spl "$out/references.bib"
tar czf "preprint/$stem.tar.gz" -C "$out" --exclude="$stem.pdf" --exclude="$supstem.pdf" .
echo "preprint/$stem.tar.gz: $(tar tzf "preprint/$stem.tar.gz" | grep -vc '/$') files"
