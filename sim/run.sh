#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/icarus
cd build/icarus
for name in cordic_core axi sweep; do
    tb="tb_$name"
    iverilog -Wall -g2012 -DDUMP -s "$tb" -o "$tb.vvp" ../../rtl/*.v "../../tb/$tb.v"
    vvp "$tb.vvp" | tee "$name.log"
    if grep -q 'FAIL' "$name.log"; then exit 1; fi
    grep -Eq '^(CORE|AXI|SWEEP) PASS ' "$name.log"
done
python3 ../../verification/check.py rtl.csv | tee metrics.log
