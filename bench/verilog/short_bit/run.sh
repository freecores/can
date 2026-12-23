#!/bin/sh
# Runs tb.v with Icarus Verilog on rtl/verilog and prints the shortest bit node a sent.
set -e
here=$(cd "$(dirname "$0")" && pwd)
rtl=$here/../../../rtl/verilog
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
iverilog -g2001 -DCAN_WISHBONE_IF -I"$rtl" -I"$here/.." -y"$rtl" -Y.v -o "$work/tb.vvp" -s tb "$here/tb.v" "$rtl/can_top.v"
for case in "80 90" "80 80" "60 70"; do
  set -- $case
  vvp -n "$work/tb.vvp" +sp=$1 +at=$2 | grep shortest
done
