#!/bin/sh
# Keep the firmware (MMIO) package power limit PL1 from being dropped to ~8 W.
# The ThinkPad firmware lowers it at random; the CPU then sits at 400 MHz while cool.
F=/sys/class/powercap/intel-rapl-mmio:0/constraint_0_power_limit_uw
MIN=${PL1_MIN_UW:-35000000}
while :; do
  cur=$(cat "$F")
  if [ "$cur" -lt "$MIN" ]; then
    echo "$MIN" > "$F" && logger -t pl1-guard "PL1 was $((cur/1000000)) W, restored to $((MIN/1000000)) W"
  fi
  sleep 2
done
