#Requires -Version 5.1
<#
Omen 16 90B diagnostic — run on the laptop as Administrator.
Dumps every source of fan / EC / thermal state accessible from Windows,
so a human or another AI can determine whether the fault is software
(EC firmware state, BIOS, driver) or hardware (dead fan / broken cable).

Usage:
  # From admin PowerShell on the laptop:
  irm https://raw.githubusercontent.com/Cruzbb88/omen-fan-90b-brief/main/diagnose_90b.ps1 | iex
  # OR if cloned:
  .\diagnose_90b.ps1

Writes a full log to C:\omen_90b_diag.txt and prints the summary.
#>

$log = 'C:\omen_90b_diag.txt'
"=== Omen 90B diagnostic started $(Get-Date -f 'yyyy-MM-dd HH:mm:ss') ===" | Out-File $log
function Section($name) { "`n=== $name ===" | Out-File $log -Append }

# -- Elevation check
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "Not elevated. Output will be incomplete. Relaunch in admin PowerShell for full EC visibility."
    "NOTE: ran without admin — some data missing." | Out-File $log -Append
}

# -- BIOS + system identity
Section 'BIOS / System'
Get-CimInstance Win32_BIOS | Select-Object Manufacturer, SMBIOSBIOSVersion, Name, ReleaseDate, SerialNumber | Out-File $log -Append
Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer, Model, SystemFamily, SystemSKUNumber, TotalPhysicalMemory | Out-File $log -Append
Get-CimInstance Win32_BaseBoard | Select-Object Manufacturer, Product, Version, SerialNumber | Out-File $log -Append

# -- Win32_Fan (often empty on laptops, but some HPs expose it)
Section 'Win32_Fan'
$fans = Get-CimInstance Win32_Fan -ErrorAction SilentlyContinue
if ($fans) { $fans | Format-List * | Out-String | Out-File $log -Append }
else { "Win32_Fan returned NOTHING. Many HP laptops do not expose fan via this class — this alone is not a fault indicator." | Out-File $log -Append }

# -- ACPI thermal zones
Section 'ACPI Thermal Zones'
try {
    Get-CimInstance -Namespace root/wmi -Class MSAcpi_ThermalZoneTemperature -ErrorAction Stop | ForEach-Object {
        $c = [Math]::Round(($_.CurrentTemperature / 10) - 273.15, 1)
        "InstanceName=$($_.InstanceName)  Temp=$c C  Active=$($_.Active)" | Out-File $log -Append
    }
} catch { "MSAcpi_ThermalZoneTemperature FAILED: $_" | Out-File $log -Append }

try {
    Get-CimInstance -Namespace root/wmi -Class MSAcpi_ThermalZoneActiveTripPoint -ErrorAction Stop | Out-File $log -Append
} catch { "MSAcpi_ThermalZoneActiveTripPoint FAILED: $_" | Out-File $log -Append }

# -- HP-specific WMI classes (exposed by HP CMI driver when present)
Section 'HP WMI namespaces / classes'
$hpFound = $false
foreach ($ns in 'root\HP\InstrumentedBIOS','root\wmi','root\HP','root\WMI') {
    try {
        $classes = Get-CimClass -Namespace $ns -ErrorAction Stop | Where-Object { $_.CimClassName -match 'HP|Omen|Fan|Thermal|Cooling' }
        if ($classes) {
            $hpFound = $true
            "`nNamespace $ns — matched classes:" | Out-File $log -Append
            $classes | Select-Object -First 25 CimClassName | Out-File $log -Append
        }
    } catch { }
}
if (-not $hpFound) { "NO HP WMI classes detected. HP CMI driver likely missing or not registered. Install from https://support.hp.com (search by serial)." | Out-File $log -Append }

# -- HP specifically: try to read fan data via the HP OMEN class if it exists
Section 'HP OMEN Gaming Hub fan read attempt'
try {
    $omenClasses = Get-CimClass -Namespace root/wmi -ErrorAction SilentlyContinue | Where-Object { $_.CimClassName -match '^(hp|Omen)' }
    if ($omenClasses) {
        foreach ($c in $omenClasses) {
            "Class: $($c.CimClassName)" | Out-File $log -Append
            try {
                Get-CimInstance -Namespace root/wmi -ClassName $c.CimClassName -ErrorAction Stop | Format-List * | Out-String | Out-File $log -Append
            } catch { "  <no instances>" | Out-File $log -Append }
        }
    } else {
        "No root/wmi classes starting with 'hp' or 'Omen' found. OMEN Gaming Hub may not be installed." | Out-File $log -Append
    }
} catch { "OMEN class enumeration failed: $_" | Out-File $log -Append }

# -- PnP devices mentioning fan / thermal / HP-IC
Section 'PnP devices (fan / thermal / HPIC)'
Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
    $_.FriendlyName -match 'Fan|Thermal|Cooling|HPIC|HPI00|ACPI\\HP' -or
    $_.InstanceId -match 'HPIC|HPI00|PNP0C0B|ACPI\\HP|PNP0C0D'
} | Select-Object Status,Class,FriendlyName,InstanceId | Format-Table -AutoSize | Out-String | Out-File $log -Append

# -- HP service processes / services
Section 'HP-related services and processes'
Get-Service | Where-Object { $_.DisplayName -match 'HP|Omen' -or $_.Name -match 'HP|Omen' } | Select-Object Name,DisplayName,Status,StartType | Out-File $log -Append
Get-Process | Where-Object { $_.ProcessName -match 'hp|omen|command' } | Select-Object ProcessName,Id,@{n='WS_MB';e={[int]($_.WorkingSet64/1MB)}} | Out-File $log -Append

# -- System event log — last 7 days, power/thermal/fan-related
Section 'Event log — Kernel-Power / Kernel-Thermal (last 7 days)'
try {
    Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-Kernel-Power','Microsoft-Windows-Kernel-Thermal-Operation'; StartTime=(Get-Date).AddDays(-7)} -MaxEvents 50 -ErrorAction Stop |
        Select-Object TimeCreated,Id,LevelDisplayName,@{n='Msg';e={$_.Message -replace "`r`n",' ' -replace '\s{2,}',' '}} | Format-Table -AutoSize | Out-String | Out-File $log -Append
} catch { "No matching events or log read failed: $_" | Out-File $log -Append }

# -- Last boot reason + uptime (in case of unexpected resets from heat)
Section 'Last boot / unexpected shutdowns'
try {
    Get-WinEvent -FilterHashtable @{LogName='System'; Id=41,6008,1076} -MaxEvents 10 -ErrorAction SilentlyContinue |
        Select-Object TimeCreated,Id,@{n='Msg';e={$_.Message -replace "`r`n",' ' -replace '\s{2,}',' '}} | Format-Table -AutoSize | Out-String | Out-File $log -Append
} catch { }

# -- LibreHardwareMonitor / OpenHardwareMonitor presence (optional, deep EC reads)
Section 'Open/LibreHardwareMonitor installed?'
$ohm = Get-ChildItem -Path 'C:\Program Files*','C:\Program Files*\WindowsApps' -Filter '*OpenHardware*' -Recurse -Directory -ErrorAction SilentlyContinue -Depth 2
$lhm = Get-ChildItem -Path 'C:\Program Files*','C:\Program Files*\WindowsApps' -Filter '*LibreHardware*' -Recurse -Directory -ErrorAction SilentlyContinue -Depth 2
if ($ohm -or $lhm) { "Found: $($ohm.FullName) $($lhm.FullName)" | Out-File $log -Append }
else { "Neither installed. Install LibreHardwareMonitor for direct EC fan reads that bypass HP's WMI: https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases" | Out-File $log -Append }

# -- Battery status (EC manages both — correlated health indicator)
Section 'Battery (also on EC — health correlation)'
Get-CimInstance Win32_Battery | Format-List * | Out-String | Out-File $log -Append

# -- Summary
Section 'Summary / Decision tree'
$bios = (Get-CimInstance Win32_BIOS).SMBIOSBIOSVersion
$fanCount = (Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match 'Fan' } | Measure-Object).Count
$hpCmiLoaded = ($null -ne (Get-CimClass -Namespace root/wmi -ErrorAction SilentlyContinue | Where-Object { $_.CimClassName -match '^hp' } | Select-Object -First 1))

@"
BIOS:                  $bios   (user reports F.26; check against this)
Fan PnP devices seen:  $fanCount
HP WMI classes present: $hpCmiLoaded  (if False, install HP CMI driver from hp.com)

Decision tree:
 - If Win32_Fan is empty AND HP WMI classes are absent — install HP CMI driver, then re-run. Most HP WMI-based fan readers depend on it.
 - If HP WMI classes ARE present but instances return 0 RPM with system hot — EC firmware fault, fans may or may not be physically OK. Proceed to HP UEFI fan test (Esc→F2→Component Tests→Cooling).
 - If Kernel-Thermal events show active trip points firing but fans don't spin — EC acknowledges heat but cannot drive fans. Likely EC-firmware stuck in fault, try 60-second EC power drain (unplug AC, hold power 60s, replug, power on).
 - If pre-boot UEFI test PASSES but Windows still sees 90B banner — software/OS-layer only; the fans are fine. Focus on reinstalling HP CMI + chipset drivers.
 - If pre-boot UEFI test FAILS or fans do not spin during the test — hardware. No software will fix it. Pursue physical reseat or fan replacement.

"@ | Out-File $log -Append

"=== Diagnostic finished $(Get-Date -f 'HH:mm:ss') ===" | Out-File $log -Append
Write-Host ""
Write-Host "Full log saved to: $log"
Write-Host ""
Get-Content $log | Select-Object -Last 35
Write-Host ""
Write-Host "To share the log with an AI: Get-Content $log | Set-Clipboard"
