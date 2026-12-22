#!/bin/sh

c1541 -format "c64-rtos,10" d64 $1

for f in *; do
  [ -f "$f" ] && c1541 -attach $1 -write "$f"
done

