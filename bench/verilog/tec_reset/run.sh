#!/bin/sh
# Runs tb.v with Icarus Verilog on rtl/verilog and prints the TEC read back after idle bits.
set -e
here=$(cd "$(dirname "$0")" && pwd)
rtl=$here/../../../rtl/verilog
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
iverilog -g2001 -DCAN_WISHBONE_IF -I"$rtl" -I"$here/.." -y"$rtl" -Y.v -o "$work/tb.vvp" -s tb "$here/tb.v" "$rtl/can_top.v"
vvp -n "$work/tb.vvp" | grep -e TEC -e "bus off"
