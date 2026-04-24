# Windows-only diagnostic path — no Linux needed

These three tools, all run from Windows, give the same definitive answer as the Linux approach. Use them in order.

---

## Tool 1 — HP PC Hardware Diagnostics Windows (official HP, runs real fan test)

This is the **Windows version** of the F2 UEFI Component Test. It runs the exact same fan test from inside Windows, talking directly to the EC through HP's driver. If this passes, the fans are physically fine and the 90B is a POST-banner bug only.

**Install:**
1. Download from https://support.hp.com/us-en/help/hp-pc-hardware-diagnostics — click the Windows downloads section, get "HP PC Hardware Diagnostics Windows" latest version.
2. Or via winget: `winget install 9N6LL58XLS76 --source msstore` (Microsoft Store listing).

**Run:**
1. Open "HP PC Hardware Diagnostics Windows" from Start.
2. Click **Component Tests** → **Cooling** (or "Fans").
3. Run the test. The tool spins each fan at max for a few seconds, reports PASS or FAIL with an error code.

**Interpret:**
- **PASS + fans audibly spin** → hardware is FINE. 90B is cosmetic. You can operate the laptop. Skip to the "what this means" section at the bottom.
- **FAIL with an error code** → note the code. It is a specific hardware diagnostic (tach fault, PWM no response, power delivery fault). That code determines which part needs replacing.
- **Fans do not audibly spin during the test** → EC firmware or power delivery issue. Tool 2 and Tool 3 will dig deeper.

---

## Tool 2 — LibreHardwareMonitor (reads EC fan RPM directly from Windows)

Open-source, free, portable. Reads fan RPMs and temperatures directly from the EC on HP Omen laptops (many community reports of working Omen 16 fan reads). Bypasses HP Omen Gaming Hub and HP CMI.

**Install:**
1. Download the latest release zip: https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases
2. Extract and run `LibreHardwareMonitor.exe` as **administrator** (required for EC access).

**Run:**
1. Expand the laptop's entry in the sidebar.
2. Look for "Fans" under "EC" or "Super I/O". You will see entries like "Fan #1", "Fan #2".
3. Note the RPM values. Run the laptop under stress (open many apps, or run `stress-ng` / CPU-heavy task) and watch the values.

**Interpret:**
- **Fans show RPM > 0 under load** → hardware FINE. EC is controlling fans. 90B is a POST-banner bug only.
- **Fans listed but stuck at 0 RPM while temps climb** → EC sees fans, commands them, but nothing happens physically. Firmware fault or cable break.
- **No fan entries at all** → EC is not exposing fan controls to Windows. Severe firmware fault — proceed to Tool 3.

---

## Tool 3 — HWiNFO64 (cross-check, alternate EC reader)

Same category as LibreHardwareMonitor but sometimes reads different EC registers. Useful as a second opinion.

**Install:** https://www.hwinfo.com/download/ (pick the "Portable" zip). Run as admin.

**Run:** Click "Sensors-only" mode. Scroll through the left panel for fan entries.

**Interpret:** same rubric as Tool 2.

---

## Tool 4 (advanced) — RWEverything, direct EC register access

Only if Tools 1-3 are all inconclusive. RWEverything reads/writes EC registers directly. **Writes can brick the laptop — read-only use here.**

1. Download: http://rweverything.com/
2. Run as admin.
3. Menu: **ACPI** → read the DSDT if HP's fan-control method is exposed there.
4. Menu: **EC** → read EC memory (registers 0x00–0xFF typically). On HP Omen, fan RPM is often at EC register offsets documented in community reverse-engineering threads (see https://github.com/hirschmann/nbfc-revive/wiki for HP configs).

This is an inspection tool, not a fix. It confirms whether the EC is even responding to reads. If EC reads return 0xFF for everything, the EC itself is in a failed state and needs full power drain or replacement.

---

## What the results mean for 90B

Combine Tools 1 + 2 into one verdict:

| HP Diagnostics | LibreHardwareMonitor | Conclusion |
|---|---|---|
| PASS | Fans spinning, valid RPM | **Hardware fine.** 90B is cosmetic. Press F1 to bypass, use the laptop, file HP support claim for the POST-banner bug. |
| PASS | No fan entries | **HP driver layer broken.** Reinstall HP CMI driver and HP OMEN Gaming Hub. Hardware is fine. |
| FAIL | Fans listed but 0 RPM | **EC firmware fault.** Do the 60-second power drain (NEXT_STEPS.md Step 1). If it persists, BIOS/EC rollback. |
| FAIL | No fan entries | **EC not responding at all.** Rare — usually means EC flash corruption or a connector fully detached. Physical repair required. |
| Fans audibly spin at any point in any test | (any) | **Hardware fine regardless of codes.** Whatever spun the fan proves the motor, cable, power rail, and at least one EC control path all work. |

---

## If Tool 1 alone passes, you can stop here

If the HP Windows diagnostic tool's fan test passes with audible fan spin, the motor/cable/power/control chain is confirmed intact. The 90B is then a POST sensor-reading glitch that can be bypassed with F1/Enter at boot. The laptop is safe to use. Monitor temps with HWiNFO64 while working and pursue HP support for the persistent banner.
