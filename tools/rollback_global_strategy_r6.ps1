param(
    [string]$Serial = '3B15AN01D8X00000',
    [string]$ModuleDir = '/data/adb/modules/FindX9ProOptimizer',
    [string]$DataDir = '/data/adb/FindX9ProOptimizer'
)

$ErrorActionPreference = 'Stop'
$Adb = 'C:\Users\90588\AppData\Local\Microsoft\WinGet\Packages\Google.PlatformTools_Microsoft.Winget.Source_8wekyb3d8bbwe\platform-tools\adb.exe'
if (-not (Test-Path -LiteralPath $Adb)) { $Adb = 'adb' }
$Command = "DATA_DIR=$DataDir sh $ModuleDir/scripts/rollback.sh"
$output = & $Adb -s $Serial exec-out su -c $Command 2>&1
$rc = $LASTEXITCODE
$output | Write-Output
$state = ((& $Adb -s $Serial shell "echo ACTIVE_PROFILE=`$(cat $DataDir/active_profile 2>/dev/null); echo SWAPPINESS=`$(cat /proc/sys/vm/swappiness); echo THERMALD=`$(getprop init.svc.thermald); echo THERMAL_CORE=`$(getprop init.svc.thermal_core)" 2>$null) -join "`n").Trim()
$state | Write-Output
"ROLLBACK_EXIT=$rc" | Write-Output
if ($rc -ne 0) { exit $rc }
if ($output -notmatch 'global strategy restored') { exit 1 }
if ($state -notmatch 'THERMALD=running' -or $state -notmatch 'THERMAL_CORE=running') { exit 1 }
'ROLLBACK_COMMAND_COMPLETE=1' | Write-Output
