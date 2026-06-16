#!/usr/bin/env bash
#
set -u

if [ $# -lt 1 ] ; then
    echo "Usage $0 <dir>" >&2
    exit 1
fi

SRC="$1"

if ! [ -d "$SRC" ] ; then
    echo "directory $SRC does not exist" >&2
    exit 2
fi

collectFilenames() {
    SRCDIR=$1
    EXISTING=$(mktemp)

    for f in "$SRCDIR"/*.html ; do
        filename=$(basename "$f")
        echo "$filename" >> "$EXISTING"
    done

    # alternative: cd "$SRCDIR" && ls *.html > "$EXISTING" && cd
    echo "$EXISTING"
}

filterLinks() {
    HTML_FILE=$1
    sed -e 's/</\n</g' "$HTML_FILE" | \
      sed -n -e '/a href/s/.*href="\([^"]*\).*/\1/p'
}

extractLinks() {
    SRCDIR=$1
    LINKS=$(mktemp)

    for f in "$SRCDIR"/*.html ; do
        for l in $(filterLinks "$f") ; do
            echo "$f" "$l" >> "$LINKS"
        done
    done
    echo "$LINKS"
}

printInvalidLinks() {
    EXISTING=$1
    LINKS=$2

    while read -r f l ; do
        if ! grep "$l" "$EXISTING" >/dev/null 2>&1 ; then
            echo "$f $l is invalid"
        fi
    done < "$LINKS"
}

printExternalLinks() {
    LINKS=$1
    grep " https" "$LINKS" | sed -e 's/$/ is external link/'
}

printUnreferenced() {
    EXISTING=$1
    LINKS=$2

    while read -r f ; do
        if ! grep " ${f}" "$LINKS" >/dev/null 2>&1 ; then
            echo "$f is not referenced"
        fi
    done < "$EXISTING"
}


# =====================================
# MAIN
# =====================================

EXISTING=$(collectFilenames "$SRC")
LINKS=$(extractLinks "$SRC")
printExternalLinks "$LINKS"
printInvalidLinks "$EXISTING" "$LINKS"
printUnreferenced "$EXISTING" "$LINKS"

rm -rf "$EXISTING" "$LINKS"

