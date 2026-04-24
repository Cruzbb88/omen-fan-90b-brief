# HP Omen 16-xf0xxx — 90B fan error, suspected software/EC fault

**For another AI running on the affected laptop. Task: get the system out of the 90B POST fault WITHOUT another teardown. User reports the fans were working normally a short time ago.**

## Read these in order
1. [ATTEMPTS.md](ATTEMPTS.md) — everything already tried. Do not re-suggest items on that list.
2. [NEXT_STEPS.md](NEXT_STEPS.md) — ordered action list with exact commands. Start at Step 1.
3. [WINDOWS_ONLY.md](WINDOWS_ONLY.md) — **Windows-only diagnostic path. User does not want Linux. Use this.**
4. [diagnose_90b.ps1](diagnose_90b.ps1) — Windows diagnostic dump.
5. [linux_diagnose.sh](linux_diagnose.sh) — Linux live-USB diagnostic (optional escape hatch; user prefers Windows-only).

---

## The case as stated by the user

- Model: **HP Omen 16-xf0xxx** (2023 AMD — Ryzen 7 7840HS, RTX 4060, Win 11 23H2)
- Error: **90B only** (the 80B reference earlier was a misread)
- Fans: not spinning
- BIOS: **F.26** (user already attempted a BIOS update — state unclear whether to F.26 or away from it)
- History:
  1. Known Omen 16 Hall-sensor lid-close defect caused backlight cuts
  2. User tore down the laptop and disconnected the Hall-sensor ribbon (often labeled JIR1 in community posts — that label is unverified on this exact board)
  3. Later reseated the ribbon; fans then did not come back; 90B appeared
  4. User explicitly says fans were working normally "not long ago"

**The user's hypothesis: this is software, not hardware.** Treat that as the primary hypothesis to test. Do not default to "open the laptop again" until software paths are exhausted.

## Already attempted by the user — do NOT re-suggest these

- BIOS update attempt (current reported version: F.26)
- **Win+B + Power BIOS recovery** (HP's bricked-BIOS recovery; does not reset EC state)
- **CMOS clear** — has NO effect on an active EC fan fault; EC re-checks tach live each boot regardless of CMOS state
- Hall-sensor ribbon reseat (initial cause, already done, did not restore fan)
- Standard reboots and Windows-level restarts

**The most likely software-only step the user has NOT yet done: a full EC power drain** — hold the power button 60 seconds with AC unplugged to force the embedded controller to lose power and re-init from scratch. This is distinct from every action above and is the single highest-leverage next move before any physical fan-connector work.

---

## Run this diagnostic BEFORE doing anything else

A full diagnostic script is in this repo: `diagnose_90b.ps1`. It dumps every source of fan / EC / thermal state Windows can see, so software-vs-hardware can be decided from data, not guessing.

On the laptop, in **admin PowerShell**:
```powershell
irm https://raw.githubusercontent.com/Cruzbb88/omen-fan-90b-brief/main/diagnose_90b.ps1 | iex
```

Output is saved to `C:\omen_90b_diag.txt`. The last page is a decision tree — read that first. Key signals:

- `Win32_Fan` empty **AND** no HP WMI classes → install HP CMI driver and re-run
- HP WMI classes present but fan instances report 0 RPM while system is warm → EC-firmware fault (try EC power drain, then BIOS downgrade)
- Kernel-Thermal events firing trip points but fans silent → EC sees heat but can't drive fans, same conclusion
- No thermal zones visible and no fan PnP devices → OS layer is blind; HP's ACPI tables may not have been parsed correctly (check if `hpcmdapi` or HP_WMI drivers failed to load)

## Linux-USB escape hatch (the definitive test)

If the Windows diagnostic is inconclusive, boot a **Linux live USB** (Ubuntu 24.04 or Fedora Workstation from rufus / balenaEtcher). Linux reads the EC directly through sysfs and lm-sensors, completely bypassing HP's Windows stack.

On the live Linux desktop, open a terminal:

```bash
sudo apt update && sudo apt install -y lm-sensors   # Ubuntu
sudo sensors-detect --auto
sensors                                              # prints all fan RPMs + temps
cat /sys/class/hwmon/hwmon*/name                     # enumerate EC sensor devices
dmesg | grep -iE 'fan|thermal|acpi|hp_wmi'           # kernel log about EC/fan
```

Decision:
- `sensors` shows fans at 0 RPM but the system is warm → EC-firmware fault, fans are instructed but not responding OR cable is broken. Confirms it is NOT a Windows issue.
- `sensors` shows fans spinning at some RPM → fans physically work. The 90B is a BIOS/POST sensor-reading glitch. Return to Windows; problem is in the POST path only, not the fan itself.
- `sensors` does not enumerate the fans at all → `hp_wmi` kernel module didn't bind, consistent with the LKML bug family for xf0xxx. Software problem.
- Fans physically audible in Linux at any point → 100% proof the hardware is fine; the fault is in the Windows/BIOS boot path.

This is the fastest way to get an objective hardware-vs-software verdict without opening the laptop.

## If even Linux shows nothing and EC drain doesn't help

At that point every software avenue is closed. The remaining possibilities are:
1. Fan cable dislodged / pinched in the region the user worked in (even though the Hall-sensor ribbon is electrically separate, the physical cables run through the same area)
2. A board-side connector socket was damaged during the ribbon reseat
3. EC flash is corrupt and needs an external SPI-flash rewrite (not a home job)

The first two require opening the laptop again. The third requires a shop with SPI-programming hardware.

---

## What 90B actually means — verified

- HP-documented, 90x error family: *"The system has detected that a cooling fan is not operating correctly. Continued operation is not recommended and may cause unpredictable behavior that could result in random shutdown, data loss, or possible system damage."*
- Source: https://support.hp.com/us-en/document/ish_6901028-6901145-16
- The EC (embedded controller) reads fan tach pulses at POST. Zero pulses or below-threshold RPM ⇒ 90B fires.
- **Pressing F1 or Enter at POST continues the boot into Windows.** This does not fix anything but gets you to the OS.

## Platform notes that rule out some stale advice

- This is an **AMD** machine. It uses **AMD Platform Secure Boot (PSB)**, NOT Intel Boot Guard. Any Omen-BIOS-mod guide citing Intel Boot Guard Profile 5 applies to older Intel-generation Omens, not this one. Do not attempt BIOS mods based on those guides.
- On AMD-generation Omens, BIOS updates typically ship bundled EC firmware. A BIOS update that introduces an EC regression can kill fan control without any hardware change. Multiple community reports describe fans reading 0 RPM immediately after a BIOS update on Omen 16 (https://h30434.www3.hp.com/t5/Gaming-Notebooks/HP-Omen-16-Fan-issues-after-bios-update/td-p/9495231).
- A related kernel bug on a LATER BIOS (F.31) is documented on LKML (https://lkml.org/lkml/2026/2/26/1523) — the xf0 fan-control firmware path has a confirmed history of regressions, independent of hardware.

## Why the software hypothesis fits the user's story

- Fans worked recently → hardware was fine
- The only physical interaction was reseating the Hall-sensor ribbon — a cable that is NOT electrically connected to the fan tach or power rails
- After ribbon reseat, fans quit
- BIOS update was attempted afterward
- No thermal shutdowns, no burning smell, no fan-noise-then-silence — just a POST warning and no spin

This pattern is consistent with EC-firmware state corruption, a fan-control driver state stuck in a fault, or a BIOS/EC version mismatch after the update attempt. It is inconsistent with a freshly-killed fan motor.

---

## Recovery sequence — software first, ordered

### Step 1 — Capture current state (safe, informational)

Run in admin PowerShell:
```powershell
Get-CimInstance Win32_BIOS | Select-Object Manufacturer, SMBIOSBIOSVersion, ReleaseDate, SerialNumber
Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer, Model, SystemFamily
(Get-CimInstance -Namespace root/wmi -Class MSAcpi_ThermalZoneTemperature -ErrorAction SilentlyContinue) | Format-List
wmic path Win32_Fan get Name, Status, DesiredSpeed, ActiveCooling
```
Report: BIOS version string, serial number, whether `Win32_Fan` returns anything at all, and whether temperatures are rising dangerously.

### Step 2 — Full power drain / EC reset (no teardown)

Unlike CMOS-battery removal (which does nothing for a live fan fault), a hardware power drain forces the EC to lose power and re-initialize its fan-control state machine on next boot. This has resolved post-BIOS-update fan errors on Omen laptops in community reports.

Procedure:
1. Shut down Windows fully (not Restart, not Sleep, Shut down).
2. Unplug the AC adapter.
3. Disconnect peripherals (USB, Thunderbolt, SD).
4. Press and hold the power button for **60 seconds** while AC is unplugged.
5. Plug AC back in. Press power once to boot.
6. Watch for POST; note whether 90B still shows, and listen for fan spin-up.

If the Omen BIOS has a "battery disconnect" or "ship mode" in the Advanced menu, use that instead — it achieves the same EC drain without AC-unplug choreography.

### Step 3 — BIOS Setup: reset to defaults + verify fan settings

1. Power on, hammer **Esc**, choose **F10** (BIOS Setup).
2. Note the exact BIOS version displayed (e.g., `F.26`).
3. Load Optimized / Factory Defaults (usually **F9**), then **F10** to save.
4. On reboot, go back into BIOS if there's a Hardware Monitor / Fan page. If BIOS itself shows `0 RPM` for the fan(s) with the system warm, that's an EC-firmware-visible fault. If BIOS shows a real RPM but Windows doesn't see fans, it's a Windows/driver issue.

### Step 4 — BIOS / EC firmware path

If the user's BIOS update attempt produced F.26 from an earlier version, and fans were working before that: **downgrade** is the first thing to try, not another upgrade.
1. Identify the previous BIOS version that was on the machine before the user's recent update attempt.
2. Pull BIOS history for 16-xf0xxx from HP's support page for the specific SKU (serial-number-based lookup at https://support.hp.com/us-en/drivers — enter serial).
3. If a rollback option is exposed in the HP BIOS Setup (some Omen builds allow it), use it. If not, and if a suitable older InstallShield-style `sp######.exe` is downloadable, run that. HP has been known to block auto-downgrade; manual rollback via recovery USB (Win+B + Power) may be required.

If the current version is F.26 and newer than F.26 exists: update to the newest version — later BIOS releases sometimes fix fan-control regressions directly.

### Step 5 — Windows / driver layer

Before any physical action, confirm the OS has current chipset and HP CMI (HP Control Management Interface) / Omen Command Center components. Reinstall or repair:
- **AMD Chipset Driver** (from AMD.com for Ryzen 7040HS series)
- **HP OMEN Command Center** / **HP OMEN Gaming Hub**
- **HP CMI driver**
- **HP Device Health Scan** (runs a fan test from Windows)

If HP Omen Gaming Hub exposes a fan-speed control page, try setting a manual fan curve. If its UI shows 0 RPM when system is hot, that confirms an EC-level fault — same signal as BIOS Hardware Monitor showing 0.

### Step 6 — Pre-boot diagnostics (HP UEFI)

Power on → **Esc** → **F2** → System Tests → Component Tests → **Cooling** / **Fan**. The fan test spins each fan at max for a few seconds. Outcome:
- **Fan audibly spins + test PASSES** → EC is happy. The 90B at POST is a transient or software-state issue. Focus on Steps 2–5.
- **Fan audibly spins + test FAILS** → tach wire or EC firmware bug. Hardware issue.
- **Fan does NOT spin at all** → power delivery or mechanical failure. Likely hardware.

This test is the fastest way to split software-vs-hardware definitively.

### Step 7 — Only if Steps 1–6 confirm hardware

Then and only then: reseat physical fan connectors per the HP service guide. Do NOT re-tear-down before finishing Steps 1–6.

---

## What to NOT do (myths that waste time)

| Action | Why not |
|---|---|
| CMOS coin-cell pull for a "BIOS reset" | CMOS clear resets BIOS settings only. The EC re-checks fans live at every POST. If the fan reads 0 RPM for any reason, 90B re-fires. |
| "Intel Boot Guard" BIOS mod guides | Wrong platform — AMD uses PSB. Those guides do not apply. |
| Disabling the fan driver in Device Manager | The check is at POST (pre-boot). Windows device state does not affect it. |
| Running fan-curve software (FanControl, SpeedFan) | Won't reach the EC if the EC itself refuses to spin the fan due to a tach fault. |
| Reseating the Hall-sensor ribbon again | Already done. Not electrically related to fan tach / power. |

## If after all software paths the error persists

The laptop is almost certainly bootable via F1 / Enter. The user can work safely if they monitor temperatures. Install **HWiNFO64** (free) and watch CPU / GPU temperatures. If CPU tops 90°C at idle or the system hard-shuts-down from heat, stop using it until the fan is repaired.

At that point the realistic options are:
1. HP in-warranty support (teardown history may complicate the claim)
2. Third-party laptop repair shop: $60–120 to diagnose, $15–35 per replacement fan (M57160-001 / M57161-001 — verified across multiple Omen 16 variants but NOT specifically attributed to xf0xxx board in any HP service manual we could find)
3. DIY: iFixit has a teardown series at https://www.ifixit.com/Device/HP_OMEN_16_Series

---

## Known-unverified / flagged-for-the-reader

- Specific board silkscreen label `JIR1`: referenced by user's prior teardown, but cannot be confirmed as the exact label in any public HP service manual.
- Fan part numbers M57161-001 and M57160-001 are confirmed on parts retailers but listed for Omen 16-b / 16-c; explicit xf0xxx attribution is absent in accessible HP documentation.
- "Pressing F1 bypasses 90B" — documented for the 90x family broadly; behavior specifically on this BIOS/model should be verified on the machine.
- "Both 80B and 90B fire together" hypothesis from an earlier draft: **not Cruz's case.** User reports 90B only.

## Full source list

- https://support.hp.com/us-en/document/ish_6901028-6901145-16 (90x error family, HP official)
- https://h30434.www3.hp.com/t5/Gaming-Notebooks/HP-Omen-16-Fan-issues-after-bios-update/td-p/9495231 (fans 0 RPM after BIOS update)
- https://h30434.www3.hp.com/t5/Gaming-Notebooks/Omen-16-Hall-sensor-repair/td-p/9576479 (Hall-sensor defect community thread)
- https://chimicles.com/hp-victus-16-and-omen-16-gaming-laptop-hall-sensor-defect-investigation/ (class-action investigation)
- https://lkml.org/lkml/2026/2/26/1523 (xf0xxx F.31 fan-control regression, Linux kernel)
- https://bbs.archlinux.org/viewtopic.php?id=301843 (Arch Linux corroboration)
- https://www.ifixit.com/Device/HP_OMEN_16_Series (teardowns)
- https://winraid.level1techs.com/t/tips-hp-omen-series-laptop-bios-mod/96409 (BIOS mod research — Intel generation; cited to disclaim, not recommend)
