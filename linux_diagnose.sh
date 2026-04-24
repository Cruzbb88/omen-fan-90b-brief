#!/usr/bin/env bash
# Omen 16-xf0xxx fan diagnostic — run from an Ubuntu live USB.
# Dumps EC / sensor / kernel data that definitively answers:
# "is the fan hardware working, or is this a software/firmware fault?"
#
# Usage (from Ubuntu live terminal):
#   curl -sSL https://raw.githubusercontent.com/Cruzbb88/omen-fan-90b-brief/main/linux_diagnose.sh | bash

set -u
LOG=/tmp/omen_90b_linux_diag.txt
: > "$LOG"

section() { echo -e "\n=== $1 ===" | tee -a "$LOG"; }
run()     { echo -e "\n\$ $*" | tee -a "$LOG"; eval "$@" 2>&1 | tee -a "$LOG"; }

section "System identity"
run cat /sys/class/dmi/id/product_name
run cat /sys/class/dmi/id/product_version
run cat /sys/class/dmi/id/bios_version
run cat /sys/class/dmi/id/bios_date
run uname -a

section "Kernel messages about EC / fan / thermal / HP"
run "dmesg | grep -iE 'hp_wmi|omen|acpi: ec|fan|thermal' | head -60"

section "Loaded HP / fan kernel modules"
run "lsmod | grep -iE 'hp_wmi|hp_accel|omen|coretemp|amd_energy|k10temp|it87|asus'"

section "Install lm-sensors if missing"
if ! command -v sensors >/dev/null 2>&1; then
  run "sudo apt-get update -y"
  run "sudo apt-get install -y lm-sensors"
fi

section "sensors-detect (auto-accept)"
run "sudo sensors-detect --auto | tail -30"

section "sensors output (THE key data)"
run "sensors"

section "Direct hwmon enumeration"
for d in /sys/class/hwmon/hwmon*; do
  if [ -d "$d" ]; then
    name=$(cat "$d/name" 2>/dev/null || echo "?")
    echo -e "\n--- $d (name=$name) ---" | tee -a "$LOG"
    for f in "$d"/fan*_input "$d"/temp*_input "$d"/pwm* "$d"/fan*_label "$d"/temp*_label; do
      [ -e "$f" ] || continue
      val=$(cat "$f" 2>/dev/null)
      echo "  $(basename "$f") = $val" | tee -a "$LOG"
    done
  fi
done

section "ACPI thermal zones"
for z in /sys/class/thermal/thermal_zone*; do
  [ -d "$z" ] || continue
  type=$(cat "$z/type" 2>/dev/null || echo "?")
  temp=$(cat "$z/temp" 2>/dev/null || echo "?")
  mode=$(cat "$z/mode" 2>/dev/null || echo "?")
  echo "  $z  type=$type  temp=$temp  mode=$mode" | tee -a "$LOG"
done

section "ACPI cooling devices (fans are listed here if EC exposes them)"
for c in /sys/class/thermal/cooling_device*; do
  [ -d "$c" ] || continue
  type=$(cat "$c/type" 2>/dev/null || echo "?")
  cur=$(cat "$c/cur_state" 2>/dev/null || echo "?")
  max=$(cat "$c/max_state" 2>/dev/null || echo "?")
  echo "  $c  type=$type  cur=$cur/max=$max" | tee -a "$LOG"
done

section "ACPI EC transactions (needs root, EC driver access)"
if [ -r /sys/kernel/debug/ec/ec0/io ]; then
  run "sudo head -c 256 /sys/kernel/debug/ec/ec0/io | xxd | head -16"
else
  echo "  /sys/kernel/debug/ec/ec0/io not accessible — boot with acpi_ec=1 or enable CONFIG_ACPI_EC_DEBUGFS" | tee -a "$LOG"
fi

section "hp-wmi specific sysfs (if loaded)"
ls -la /sys/devices/platform/hp-wmi 2>&1 | tee -a "$LOG"
for f in /sys/devices/platform/hp-wmi/*; do
  [ -f "$f" ] && echo "$f = $(cat "$f" 2>/dev/null)" | tee -a "$LOG"
done

section "Try to trigger fan with stress — does EC respond?"
echo "Running 20s CPU stress to force the EC to command fans on..." | tee -a "$LOG"
if command -v stress-ng >/dev/null 2>&1; then :; else run "sudo apt-get install -y stress-ng"; fi
( run "timeout 20 stress-ng --cpu 0 --cpu-load 100 &" ) >/dev/null 2>&1
sleep 8
run "sensors"
sleep 13
run "sensors"

section "Summary interpretation"
cat <<EOF | tee -a "$LOG"

Decision tree based on results above:

 * If 'sensors' shows any fan with RPM > 0 at any point (especially under stress) → hardware is FINE. The 90B POST banner is a firmware / sensor-reading bug only. The user can operate the laptop safely.

 * If 'sensors' shows fan reported at 0 RPM but temperatures are visible and rising → the EC sees heat but is NOT driving fans. Most likely EC firmware stuck in fault. Try a full 60-second power-button hold with AC unplugged. If that does not work, BIOS/EC firmware rollback is the next move.

 * If no fan entries appear at all in hwmon or sensors → hp_wmi did not bind. This is consistent with the LKML fan-control regression pattern for xf0xxx. Software / firmware fault.

 * If the hp-wmi sysfs has no fan attributes AND acpi cooling_device enumerates no type='Fan' entries → the ACPI table itself doesn't describe the fans to the OS. That is NOT a fan hardware failure; it is a BIOS-parsed DSDT problem.

Full log saved to $LOG
EOF

echo
echo "--- Last 40 lines of log (printed to screen) ---"
tail -n 40 "$LOG"
echo
echo "To share with an AI: cat $LOG | xclip -sel clip   (or upload the file directly)"
