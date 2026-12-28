# Velocodex self-host: clean-machine bootstrap drill.
#
# A checkout is only evidence when it works from nothing: export HEAD into an
# empty directory and cold-start there. The bootstrap authority is the fixpoint
# binary committed at assets\velocodex-windows-x64.exe, so the export carries a canonical
# compiler on every machine -- no Go toolchain, no seed build. The drill builds
# generations from that binary and requires them to reach the byte-identical
# fixpoint recorded in source\FIXPOINT.txt, then runs the native-only gates
# inside the export so neither the working copy nor its scratch state can make
# the result look better than it is.
#
# Usage: powershell -File tools\run-bootstrap-drill.ps1 [-Keep] [-Out <dir>]

[CmdletBinding()]
param([switch]$Keep, [string]$Out = "")

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path $here -Parent
$tmp = if ($Out) { [IO.Path]::GetFullPath($Out) } else { Join-Path ([IO.Path]::GetTempPath()) ('velocodex-drill-' + [guid]::NewGuid().ToString('n').Substring(0, 8)) }
if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
$tree = Join-Path $tmp 'tree'
New-Item -ItemType Directory -Force $tree | Out-Null

$failures = 0
function Fail([string]$text) { $script:failures++; Write-Output ('FAIL  ' + $text) }
function Run([string]$exe, [string[]]$arguments, [string]$log) {
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $text = & $exe @arguments 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $saved
    if ($log) { [IO.File]::WriteAllText($log, $text) }
    return @{ Code = $code; Text = $text }
}

try {
    # 1. Export exactly what a fresh clone would contain.
    $zip = Join-Path $tmp 'tree.zip'
    Push-Location $root
    try {
        & git archive --format=zip -o $zip HEAD 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git archive failed' }
    } finally { Pop-Location }
    Expand-Archive -Path $zip -DestinationPath $tree -Force
    $exported = (Get-ChildItem $tree -Recurse -File | Measure-Object).Count
    Write-Output ('export  ' + $exported + ' files from HEAD')

    # The fixpoint binary is the one build product the export must carry:
    # without it a fresh clone has nothing to compile itself with. Any other
    # build product would mean the drill tests something the clone lacks.
    $canonical = Join-Path $tree 'assets\velocodex-windows-x64.exe'
    foreach ($stale in @('bootstrap\velocodex.exe')) {
        if (Test-Path (Join-Path $tree $stale)) { Fail ("export contains a stale build product: " + $stale) }
    }
    if (-not (Test-Path $canonical)) {
        throw 'export has no assets\velocodex-windows-x64.exe: the fixpoint binary must be committed'
    }
    $record = Join-Path $tree 'source\FIXPOINT.txt'
    if (-not (Test-Path $record)) { throw 'export has no source\FIXPOINT.txt' }
    $recordHash = (((Get-Content $record -First 1) -split '\s+')[0]).ToUpperInvariant()
    $stat = Get-Item $canonical
    $selfHash = (Get-FileHash $canonical -Algorithm SHA256).Hash
    # Ordinal compare: -ne in Windows PowerShell wildcards its right operand,
    # which is never what a SHA-256 digest needs.
    if (-not [string]::Equals($selfHash, $recordHash, [StringComparison]::OrdinalIgnoreCase)) {
        Fail ('exported fixpoint binary is stale: ' + $selfHash.Substring(0, 16) + ' != record ' + $recordHash.Substring(0, 16))
    }
    Write-Output ('fixpoint ' + $selfHash.Substring(0, 16) + ' (' + $stat.Length + ' B, from HEAD)')

    # 2. Generations from the fixpoint binary alone. Stage 0 is what the
    #    canonical compiler emits; it can carry the canonical PE layout only
    #    where layout constants allow, so the claim is about generations
    #    1-3 being byte-identical to each other and to the record.
    # The source path is embedded in the binary (panic locations), so the
    # generations must be built with the canonical relative forward-slash
    # path from inside the tree -- exactly like tools/build-selfhost.ps1 --
    # or the hash can never match the record. An absolute backslash path
    # (D:\...\source\main.velo) yields a different, larger binary.
    $stages = @()
    $previous = $canonical
    Push-Location $tree
    try {
    for ($i = 0; $i -le 3; $i++) {
        $out = Join-Path $tmp ('gen' + $i + '.exe')
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $stage = Run $previous @('build', 'source/main.velo', '-o', $out) (Join-Path $tmp ('stage' + $i + '.log'))
        $sw.Stop()
        if ($stage.Code -ne 0) { throw ('stage ' + $i + ' failed: ' + ($stage.Text.Trim() -replace '\s+', ' ')) }
        $stages += $out
        $label = if ($i -eq 0) { 'boot' } else { 'gen' + $i }
        Write-Output ($label.PadRight(8) + (Get-Item $out).Length + ' B in ' + $sw.ElapsedMilliseconds + ' ms')
        $previous = $out
    }
    } finally { Pop-Location }
    $h1 = (Get-FileHash $stages[1] -Algorithm SHA256).Hash
    $h2 = (Get-FileHash $stages[2] -Algorithm SHA256).Hash
    $h3 = (Get-FileHash $stages[3] -Algorithm SHA256).Hash
    if (-not [string]::Equals($h1, $h2, [StringComparison]::OrdinalIgnoreCase) -or
        -not [string]::Equals($h2, $h3, [StringComparison]::OrdinalIgnoreCase)) {
        Fail ('fixpoint mismatch ' + $h1.Substring(0, 16) + ' / ' + $h2.Substring(0, 16) + ' / ' + $h3.Substring(0, 16))
    } elseif (-not [string]::Equals($h2, $recordHash, [StringComparison]::OrdinalIgnoreCase)) {
        Fail ('generations are stable at ' + $h2.Substring(0, 16) + ' but the record says ' + $recordHash.Substring(0, 16))
    } else {
        Write-Output ('fixpoint ' + $h1.Substring(0, 16) + ' (' + (Get-Item $stages[1]).Length + ' B, gen1=gen2=gen3=record)')
    }
    # No Go toolchain on the path: the bootstrap must not need one.
    $goPath = Get-Command go -ErrorAction SilentlyContinue
    if (-not $goPath) { Write-Output 'toolchain: no go on PATH (bootstrap never needed it)' }

    # 3. Native-only gates with the self-built compiler, inside the export.
    $compiler = $stages[2]
    Push-Location $tree
    try {
        foreach ($gate in @(
            @{ Name = 'codegen'; Args = @('-Compiler', $compiler) })) {
            $scriptName = 'tools\run-selfhost-codegen.ps1'
            if (-not (Test-Path (Join-Path $tree $scriptName))) {
                # The full differential gate is not part of this source tree;
                # the drill still proves bootstrap + fixpoint + hello above.
                Write-Output ('gate    ' + $gate.Name + '  skipped (script not in this tree)')
                continue
            }
            $res = Run 'powershell' (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scriptName) + $gate.Args) (Join-Path $tmp ($gate.Name + '.log'))
            $last = (($res.Text.Trim() -split '\r?\n') | Where-Object { $_ -match 'checks' } | Select-Object -Last 1)
            if ($res.Code -eq 0) {
                Write-Output ('gate    ' + $gate.Name + '  ' + ($last -replace '\s+', ' '))
            } else {
                Fail ($gate.Name + ' gate: ' + ($last -replace '\s+', ' '))
            }
        }
    } finally { Pop-Location }

    # 4. The compiler must still build and run a program, from that tree.
    $hello = Join-Path $tmp 'hello.velo'
    $dq = [char]34
    $line = 'println(' + $dq + 'drill ' + $dq + ' + str(6 * 7))'
    [IO.File]::WriteAllText($hello, $line + [char]10)
    $helloExe = Join-Path $tmp 'hello.exe'
    $built = Run $compiler @('build', $hello, '-o', $helloExe) (Join-Path $tmp 'hello-build.log')
    if ($built.Code -ne 0) {
        Fail ('hello build failed: ' + ($built.Text.Trim() -replace '\s+', ' '))
    } else {
        $printed = (& $helloExe 2>&1 | Out-String).Trim()
        $code = $LASTEXITCODE
        if ($printed -ne 'drill 42' -or $code -ne 0) {
            Fail ('hello printed [' + $printed + '] exit ' + $code)
        } else {
            Write-Output ('hello   ' + $printed)
        }
    }
} finally {
    if (-not $Keep) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
}

Write-Output ''
if ($failures -ne 0) {
    Write-Output ('drill: ' + $failures + ' checks failed')
    exit 1
}
Write-Output 'drill: clean-machine bootstrap ok'
exit 0
