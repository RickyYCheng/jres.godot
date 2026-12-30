# PowerShell 7. All edits, imports and intentionally invalid inputs stay in fresh copies.
param(
    [Parameter(Mandatory)][string]$Godot,
    [switch]$Editor
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$Godot = (Get-Command -Name $Godot -CommandType Application -ErrorAction Stop).Source
if ($Editor -and -not $IsWindows) { throw 'The isolated graphical editor harness requires Windows.' }
$runName = 'jres-verify-' + [Guid]::NewGuid().ToString('N')
$temp = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path
$work = (New-Item -ItemType Directory -Path (Join-Path $temp $runName)).FullName
$output = (New-Item -ItemType Directory -Path (Join-Path $root ".artifacts/$runName")).FullName
$full = Join-Path $work 'suite'
$isolated = Join-Path $work 'consumer'

function Invoke-JResCheck {
    param([string]$Folder, [string]$Label, [string[]]$Arguments, [string]$Expected)
    $log = Join-Path $output "$Label.log"
    & $Godot --headless --path $Folder --log-file $log @Arguments 2>&1 | Out-Null
    $code = $LASTEXITCODE
    $text = Get-Content -Raw -Encoding utf8 -LiteralPath $log
    $bad = $text -match '(?m)^(?:SCRIPT ERROR|ERROR|WARNING|FATAL):'
    if ($Label -eq 'assignment') {
        # One native refusal from direct assignment, one from JRes. No other errors.
        $errors = @($text -split '\r?\n' | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR|WARNING|FATAL):' })
        $bad = $errors.Count -ne 2 -or $errors[0] -ne 'ERROR: RectangleShape2D size cannot be negative.' -or $errors[1] -ne $errors[0]
    }
    if ($Label -eq 'refusal') {
        # Only the three explicitly rejected loads are allowed to log errors.
        $expectedErrors = '^(ERROR: (Resource file not found: user://external\.jres|Error loading resource: .(?:user://external|res://denied)\.jres|JRes \$: Unexpected root type\.|Failed loading resource: res://denied\.jres|Failed to load script "res://rejected_preload.gd")|SCRIPT ERROR: Parse Error: Could not preload resource file "res://denied.jres")'
        $other = $text -split '\r?\n' | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR|WARNING|FATAL):' -and $_ -notmatch $expectedErrors }
        $bad = ($other.Count -gt 0) -or $text -notmatch 'Could not preload resource file "res://denied.jres"'
    }
    if ($code -ne 0 -or $bad -or ($Expected -and $text -notmatch $Expected)) {
        throw "$Label failed ($code). See $log"
    }
    $summary = ($text -split '\r?\n' | Where-Object { $_ -match '^JRES_' }) -join ' '
    Write-Output "PASS $Label $summary"
}

function New-JResConsumer {
    param([string]$Folder, [switch]$WithEditor)
    New-Item -ItemType Directory -Path "$Folder/addons" | Out-Null
    Copy-Item -LiteralPath "$root/addons/jres" -Destination "$Folder/addons" -Recurse
    Copy-Item -LiteralPath "$root/examples" -Destination $Folder -Recurse
    Copy-Item -Path "$root/tests/consumer/*" -Destination $Folder
    $settings = Get-Content -Raw -LiteralPath "$root/project.godot" -Encoding utf8
    $settings = $settings.Replace('config/name="JRes"', ('config/name="' + $runName + '"' + [char]10 + 'run/main_scene="res://startup.tscn"'))
    $extra = ''
    if ($WithEditor) {
        # Demonstrate an exported field visible in the Inspector but outside the file contract.
        '@export var preview_only: String = "editor preview"' | Add-Content -LiteralPath "$Folder/examples/hit.gd" -Encoding utf8
        New-Item -ItemType Directory -Path "$Folder/addons/qa" | Out-Null
        Copy-Item -Path "$root/tests/editor/*" -Destination "$Folder/addons/qa"
        $extra = ', "res://addons/qa/plugin.cfg"'
    }
    $settings.Replace(', "res://addons/vest/plugin.cfg"', $extra) | Set-Content -LiteralPath "$Folder/project.godot" -Encoding utf8
    if (Test-Path -LiteralPath "$Folder/addons/vest") { throw 'Unexpected Vest dependency' }
}

try {
    Write-Output "Reports in $output"
    New-Item -ItemType Directory -Path $full | Out-Null
    foreach ($entry in 'addons', 'tests', 'examples', 'project.godot') {
        Copy-Item -LiteralPath "$root/$entry" -Destination $full -Recurse
    }
    Invoke-JResCheck $full 'import' @('--import') 'first_scan_filesystem'
    Invoke-JResCheck $full 'vest' @('--script', 'res://tests/run.gd', '--quit-after', '1500') 'JRES_TESTS count=[1-9]\d* success=true'

    New-JResConsumer $isolated
    Invoke-JResCheck $isolated 'consumer-import' @('--import') 'first_scan_filesystem'
    Invoke-JResCheck $isolated 'consumer' @('--quit-after', '100') 'JRES_CONSUMER PASSED'
    Invoke-JResCheck $isolated 'assignment' @('--script', 'res://assignment.gd', '--quit-after', '100') 'JRES_ASSIGNMENT PASSED'
    foreach ($extension in '.jres', '.jres.uid') {
        Rename-Item -LiteralPath "$isolated/examples/shared$extension" -NewName "moved$extension"
    }
    Invoke-JResCheck $isolated 'move-import' @('--import') 'first_scan_filesystem'
    Invoke-JResCheck $isolated 'move' @('--quit-after', '100', '--', '--moved') 'JRES_CONSUMER PASSED'
    (Get-Content -LiteralPath "$isolated/startup.tscn" -Raw).Replace('startup.gd', 'refusal.gd') |
        Set-Content -LiteralPath "$isolated/refusal.tscn" -Encoding utf8
    '{"$version":1,"$schema":1,"$type":"Unlisted","value":10}' | Set-Content -LiteralPath "$isolated/denied.jres" -Encoding utf8
    'extends Node', 'const UNKNOWN = preload("res://denied.jres")' | Set-Content -LiteralPath "$isolated/rejected_preload.gd" -Encoding utf8
    Invoke-JResCheck $isolated 'refusal' @('res://refusal.tscn', '--quit-after', '100') 'JRES_REFUSAL external=true unlisted=true preload=true valid=true'

    if ($Editor) {
        $ui = Join-Path $work 'editor'
        New-JResConsumer $ui -WithEditor
        foreach ($mode in 'create', 'reopen', 'edit', 'verify', 'config') {
            $log = Join-Path $output "$mode.log"
            & "$PSScriptRoot/windows_editor.ps1" -Godot $Godot -Project $ui -Log $log -Mode $mode
            $text = Get-Content -LiteralPath $log -Raw -Encoding utf8
            if ($text -notmatch "JRES_EDITOR $mode PASSED" -or $text -match '(?m)^(?:FAIL |SCRIPT ERROR:|ERROR:|WARNING:)') {
                throw "Editor case $mode failed. See $log"
            }
            Copy-Item -Path "$ui/.godot/$mode-*.png" -Destination $output
            Write-Output "PASS editor $mode"
        }
    }
} finally {
    # Never follow links or clean anything outside this newly allocated test directory.
    $actual = (Resolve-Path -LiteralPath $work).Path
    if ($actual -ne (Join-Path $temp $runName) -or (Get-Item -LiteralPath $actual).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or
            (Get-ChildItem -LiteralPath $actual -Force -Recurse -Attributes ReparsePoint)) {
        throw "Unexpected test directory layout. Retained $actual."
    }
    Remove-Item -LiteralPath $actual -Recurse -Force
}
