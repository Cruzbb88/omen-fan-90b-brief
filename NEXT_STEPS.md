# Next steps — ordered by likelihood, do them top to bottom

Every step below is something that has NOT yet been tried. Run each in order and note which one resolves the 90B. Stop as soon as fans spin.

---

## Step 1 — Full EC power drain (strict procedure, not the same as CMOS clear)

This is the single most likely software-only fix that hasn't been performed. The EC (embedded controller) manages fans. After a corrupted state or a BIOS update, the EC can latch into a fault condition that survives normal reboots, CMOS clear, and even Win+B recovery. Only full power loss at the EC's own rails clears it.

1. Fully shut down Windows (not Sleep, not Restart — Shut down).
2. Unplug the AC charger.
3. Remove all peripherals (USB, Thunderbolt, SD card, headset).
4. Press and hold the **power button for 60 seconds straight**. Keep holding even if the laptop briefly clicks or beeps partway through. Full 60 seconds.
5. Release the power button.
6. Wait 10 seconds.
7. Plug AC back in.
8. Press power once to boot normally.

If the HP BIOS Setup has an "Advanced → Battery Test / Battery Disconnect / Ship Mode" option, using that before the 60-second hold is even more effective — it electrically isolates the internal battery from the board so the EC truly loses power.

**Expected outcome if this works:** POST completes without 90B, fans spin at boot briefly, system behaves normally.

---

## Step 2 — HP UEFI pre-boot Component Test (Cooling)

This is the definitive hardware-vs-software test and does not involve any teardown.

1. Power on, immediately tap **Esc**.
2. At the HP Startup Menu, press **F2** (System Diagnostics).
3. Choose **Component Tests** → **Cooling** (may be called "Fan" on some firmware).
4. Run the test. Each fan should spin up to max for a few seconds.

Interpret the result:
- **Both fans audibly spin, test PASSES** → hardware fine. 90B at POST is a firmware-state or sensor-reading bug. Continue to Step 3.
- **Test FAILS with audible fan spin** → tach wire broken or fan controller IC on motherboard failing. Hardware issue, software cannot fix.
- **Fans don't spin at all during the test** → power delivery to fan header is absent. EC firmware fault or cable disconnect/damage.

---

## Step 3 — Linux live USB, definitive EC read

If Step 2 showed fans spinning but 90B still fires, OR Step 2 was inconclusive, this confirms whether the EC itself sees and controls the fans.

### Build the USB (on the working desktop, not the laptop)

1. Download Ubuntu 24.04.1 Desktop ISO: https://ubuntu.com/download/desktop
2. Flash to a USB stick using Rufus (https://rufus.ie/) or balenaEtcher. 8 GB stick minimum.
3. Pick "Partition scheme: GPT", "Target system: UEFI (non CSM)" in Rufus.

### Boot the Omen from USB

1. With USB inserted, power on and tap **F9** for the one-time boot menu.
2. Select the USB device.
3. Choose "Try Ubuntu" (do not install — live mode only).

### Run the EC diagnostic

Open Terminal in Ubuntu, run:
```bash
# Install and detect sensors
sudo apt update
sudo apt install -y lm-sensors
sudo sensors-detect --auto

# Read everything
sensors                                         # fan RPMs + temps
cat /sys/class/hwmon/hwmon*/name                # enumerate EC sensor devices
ls -la /sys/class/hwmon/hwmon*/                 # see which fan/temp attributes exist
for f in /sys/class/hwmon/hwmon*/fan*_input; do echo "$f: $(cat $f)"; done

# HP-specific kernel messages
dmesg | grep -iE 'hp_wmi|omen|fan|thermal|acpi|ec '

# Try to force fans via HP module if loaded
lsmod | grep -iE 'hp_wmi|hp_accel|omen'
```

Or run the `linux_diagnose.sh` script from this repo:
```bash
curl -sSL https://raw.githubusercontent.com/Cruzbb88/omen-fan-90b-brief/main/linux_diagnose.sh | bash
```

Interpret:
- **Fans show any RPM > 0** → hardware is physically fine and the EC is working. The 90B is a POST-banner-only bug that does not affect real operation. Use the laptop; monitor temps; file HP support case.
- **Fans show 0 RPM but temperatures visible** → EC sees heat but cannot or will not drive fans. Firmware fault. Proceed to Step 4.
- **No fans enumerated, no thermal data** → `hp_wmi` didn't bind or EC is not responding at all. Matches the known LKML bug family for xf0xxx. Proceed to Step 4.

---

## Step 4 — BIOS rollback to pre-regression version

Only relevant if earlier steps prove the fans are controllable but the EC won't drive them in the current BIOS/EC firmware. Rolls back the EC firmware bundled with BIOS to a version where fans worked.

1. On the working desktop, go to https://support.hp.com/us-en/drivers — enter the Omen's serial number.
2. Find "BIOS" section, look for all available versions. You need the one that was installed BEFORE the fan failure started.
3. Download the `sp######.exe` softpaq for that older version.
4. Copy it to USB.
5. On the Omen, run it as administrator. It launches HP's BIOS updater. Select "Downgrade" if prompted — HP sometimes hides this behind a secondary confirmation.
6. Reboot. Check whether 90B resolves.

Alternative — use the "BIOS rollback" function exposed in some HP BIOS Setup menus:
- Power on → Esc → F10 (BIOS Setup)
- Advanced → BIOS Rollback (if present)

Not all Omen 16 builds expose this. If the user's does, it's the cleanest path.

---

## Step 5 — HP CMI / OMEN Gaming Hub driver reinstall

If diagnose_90b.ps1 showed no HP WMI classes, Windows's view of the EC is degraded. Restoring HP's control stack can bring fans back at the Windows layer even if the POST banner persists.

1. From HP Support for your SKU, download:
   - **HP Client Management Interface (CMI)** — the driver that exposes HP WMI classes
   - **HP OMEN Gaming Hub** (or **HP OMEN Command Center** on older builds)
   - **HP Hotkey UWP Service**
2. Uninstall any existing copies first (Settings → Apps → find each, remove).
3. Reboot.
4. Install each in the above order, rebooting between.

---

## Step 6 — If everything above has been done and 90B still fires

Hardware fault is now the only remaining possibility. Options, cheapest first:

- Third-party laptop repair shop: $60–120 for diagnosis, expected verdict is reseat or replace fan ($15–35 part).
- DIY fan replacement: iFixit guide at https://www.ifixit.com/Device/HP_OMEN_16_Series. Replacement fans (M57160-001, M57161-001) verified on Omen 16-b / 16-c — xf0 fit should be confirmed visually.
- HP out-of-warranty repair: $120–250 fan replacement, up to $600 if they call it a motherboard issue.

If the user does another teardown themselves: trace each fan's cable from the fan back to the motherboard header, looking for a pinch, kink, or partially seated connector. Reseat each fan connector with a firm, fully flush push. Do not touch the JIR1 Hall-sensor ribbon.

---

## How to report results back to the AI for analysis

After each step, capture the output and give it to the AI:

- After Step 2 UEFI test: report PASS/FAIL and whether fans audibly spun.
- After Step 3 Linux: share `sensors` output + `dmesg | grep -i fan` output.
- After Step 4 rollback: share BIOS version before/after.
- After Step 5 driver reinstall: re-run `diagnose_90b.ps1` and share the log.

Each step produces an unambiguous signal that narrows the diagnosis to one class of cause.
