# Attempts log — HP Omen 16-xf0xxx 90B fan error

Chronological record of what has been tried on the user's machine. Any AI reading this brief must assume each of these was already executed and did NOT resolve the 90B error. Do not re-suggest items on this list without clearly acknowledging they were already tried.

## Symptom state
- **Error code:** 90B only (80B was a misread in an earlier report)
- **Fans:** not spinning at any point observed by user
- **BIOS:** F.26 as of last check (user attempted a BIOS update; outcome unclear)
- **History:** fans worked normally shortly before the initial teardown for the Hall-sensor ribbon issue
- **Temperatures:** laptop boots and runs Windows after pressing F1/Enter to bypass the warning

## Attempted and confirmed to NOT resolve 90B

1. **Hall-sensor ribbon disconnect → reseat.** Initial teardown disconnected the ribbon to work around the Omen 16 Hall-sensor lid-close defect. Ribbon has since been reseated. No change to 90B.

2. **BIOS update.** User attempted an HP BIOS update. Current reported version is F.26. Whether the update completed cleanly or was interrupted is unclear. No change to 90B.

3. **Win+B + Power BIOS recovery.** HP's documented corrupted-BIOS recovery sequence. Intended for recovering a bricked or partially written BIOS from a backup partition. Does NOT reset the EC's runtime fan-control state. No change to 90B.

4. **CMOS reset.** Standard CMOS clear — user has done this per their statement. Resets BIOS settings (user preferences, boot order, etc.) but does NOT reset the EC, which re-checks fan tach live at every POST. No change to 90B.

5. **Plugging the Hall-effect sensor back in after the initial teardown.** Confirmed physically reconnected. JIR1 (or whatever the silkscreen label is on the xf0 board) is electrically separate from the fan tach/power rails. This reconnect alone is not sufficient to restore fans if the fault is elsewhere. No change to 90B.

6. **Normal reboots and Windows restarts.** Many cycles. No change to 90B.

## NOT yet tried, ordered by likelihood of resolving without teardown

1. **Full EC power drain (60-second power-button hold, AC unplugged).** Distinct from CMOS clear. Forces the embedded controller to lose all rail power and re-initialize its fan-control state machine from scratch. This has not been confirmed done. Highest leverage of any remaining software step.

2. **HP UEFI Component Test (Esc at boot → F2 → System Tests → Component Tests → Cooling).** Definitive hardware-vs-software split. If the UEFI test spins the fans successfully, the hardware is fine — the fault is in Windows POST-banner logic or driver state. If the test fails or the fans don't spin, it is a hardware or EC-firmware fault.

3. **Linux live USB + lm-sensors.** Reads the EC through sysfs, bypassing every Windows and HP software layer. Gives an objective answer on whether the EC itself sees the fans and reports valid RPM, or whether it truly cannot drive them.

4. **BIOS downgrade to the version that was running before fans failed.** If user's recent BIOS update introduced an EC-firmware regression (documented pattern on Omen 16), rolling back is the fix. Requires SKU-specific older BIOS package from HP support.

5. **Reinstall HP CMI driver + OMEN Gaming Hub.** If Windows sees no HP WMI fan data, software-layer restart of HP's control stack.

## Observations worth including when talking to the AI
- The physical interaction that preceded the failure was the Hall-sensor ribbon — not a fan connector. This means either (a) a fan connector was coincidentally disturbed in the same teardown, (b) the BIOS update that was attempted afterward caused EC regression, or (c) some latched EC fault entered that even CMOS clear cannot touch.
- The user has explicitly stated the fans were working normally shortly before any intervention. Treat that as primary evidence that the hardware is intact — until UEFI F2 test or Linux sensors prove otherwise.
- The user does NOT want to open the laptop again unless software options are definitively exhausted.
