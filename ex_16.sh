#!/usr/bin/env bash

if [ $# -ne 2 ] ; then
  echo "Usage: $0 <input dir>  <output name>" >&2
  exit 1
fi

if [ ! -d "$1" ] ; then
  echo "Directory $1 does not exist" >&2
  exit 2
fi

if [ ! -w . ] ; then
  echo "Current directory is not writable. Cannot create output" >&2
  exit 3
fi


calc() {
    orig_size=$1
    archive_name=$2

    archive_size=$(du -b -s "$archive_name" | awk '{print $1}')
    rel=$(echo "2 k $archive_size 100 * $orig_size / p" | dc)
    file_name=$(basename "$archive_name")
    echo "$file_name ${rel}%"
}


dir_size=$(du -b -s "$1" | awk '{print $1}')

tmp=$(mktemp -d)

if type tar > /dev/null 2>&1 ; then 
    archive="$tmp/$2.tar.gz"
    tar cfz "$archive" "$1"
    calc "$dir_size" "$archive"

    archive="$tmp/$2.tar.bz2"
    tar cfj "$archive" "$1"
    calc "$dir_size" "$archive"
else
    echo "tar not available" >&2
fi


if type zip > /dev/null 2>&1 ; then 
    archive="$tmp/$2.zip"
    zip -qr "$archive" "$1"
    calc "$dir_size" "$archive"
else
    echo "zip not available" >&2
fi


if type rar > /dev/null 2>&1 ; then 
    archive="$tmp/$2.rar"
    rar a "$archive" -idq "$1"
    calc "$dir_size" "$archive"
else
    echo "rar not available" >&2
fi


smallest=$(du -b "${tmp}"/* | sort -n | awk 'NR==1{print $2}')
mv "$smallest" .

rm -rf "$tmp"

