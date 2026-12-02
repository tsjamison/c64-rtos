#!/bin/bash
# Unpack 64tass and VICE (no root needed) into ~/opt for this session, and
# copy the C64 ROMs from tools/roms. Needs archive.ubuntu.com allowed.
#   tools/setup-vice.sh
#   ~/opt/root/usr/bin/64tass ...      (assembler)
#   tools/c64run.py test1              (run a program headless)
set -e
REPO=$(cd "$(dirname "$0")/.." && pwd)
OPT=$HOME/opt
mkdir -p "$OPT/debs" "$OPT/root"
cd "$OPT/debs"

if [ ! -x "$OPT/root/usr/bin/x64sc" ]; then
    apt-get download 64tass vice >/dev/null
    # GTK and GLEW for x64sc, plus anything they need that isn't installed
    pk=$(apt-cache depends --recurse --no-recommends --no-suggests \
         --no-conflicts --no-breaks --no-replaces --no-enhances \
         libgtk-3-0 libglew2.2 2>/dev/null | grep -v '^ ' | grep -v '^<' | sort -u)
    need=""
    for p in $pk; do dpkg -s "$p" >/dev/null 2>&1 || need="$need $p"; done
    [ -n "$need" ] && apt-get download $need >/dev/null 2>&1 || true
    for d in *.deb; do dpkg -x "$d" "$OPT/root"; done
fi

rm -rf "$OPT/vicedata"
cp -r "$OPT/root/usr/share/vice" "$OPT/vicedata"
cp "$REPO"/tools/roms/*.bin "$OPT/vicedata/C64/"

command -v xvfb-run >/dev/null || echo "warning: xvfb-run not found"
export LD_LIBRARY_PATH=$OPT/root/usr/lib/x86_64-linux-gnu:$OPT/root/lib/x86_64-linux-gnu
if ldd "$OPT/root/usr/bin/x64sc" | grep -q "not found"; then
    ldd "$OPT/root/usr/bin/x64sc" | grep "not found"; exit 1
fi
"$OPT/root/usr/bin/64tass" --version
echo "VICE ready: $OPT/root/usr/bin/x64sc"
