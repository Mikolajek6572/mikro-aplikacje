#!/bin/bash
# Pakuje linux-unpacked do <nazwa>-linux.tar.gz z prawami do uruchamiania (wolane z zbuduj.mjs przez WSL).
# pakuj-linux.sh <linux-unpacked> <nazwa-folderu> <plik-wykonywalny> <folder-wyjscia>
set -e
SRC=$(readlink -f "$1"); TOP=$2; EXE=$3; OUT=$(readlink -f "$4")
T=$(mktemp -d)
cp -r "$SRC" "$T/$TOP"
cd "$T/$TOP"
find . -type d -exec chmod 755 {} +
find . -type f -exec chmod 644 {} +
chmod 755 "$EXE" chrome_crashpad_handler
chmod 4755 chrome-sandbox
cd "$T"
tar --owner=0 --group=0 -czf "$TOP-linux.tar.gz" "$TOP"
cp "$TOP-linux.tar.gz" "$OUT/"
rm -rf "$T"
