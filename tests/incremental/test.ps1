param(
    [string]$Velo = ""
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
if (-not $Velo) { $Velo = Join-Path $root 'assets\velocodex-windows-x64.exe' }
$Velo = (Resolve-Path $Velo).Path
$cache = Join-Path $env:TEMP 'velocodex-cache'
$work = Join-Path $root 'build\incremental-test'
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory -Force -Path $work | Out-Null

function Assert($cond, $msg) {
    if (-not $cond) {
        Write-Host "FAIL: $msg"
        exit 1
    }
    Write-Host "ok: $msg"
}

function CleanCache() { & $Velo clean | Out-Null }

function CacheFiles() {
    if (-not (Test-Path $cache)) { return 0 }
    return @(Get-ChildItem $cache -Recurse -File -ErrorAction SilentlyContinue).Count
}

# 1. Small program stays on one-shot path with no cache files.
CleanCache
$helloOut = Join-Path $work 'hello.exe'
& $Velo build examples\hello.velo -o $helloOut | Out-Null
Assert ($LASTEXITCODE -eq 0) "hello build succeeds"
$helloText = (& $helloOut | Out-String)
Assert ($helloText -match 'Halo, dunia!') "hello output correct"
Assert ((CacheFiles) -eq 0) "small hello creates no incremental cache files"

# 2. >= 2000 lines uses default hybrid incremental cache (manifest + exe cache).
$big = Join-Path $work 'big.velo'
$sb = New-Object System.Text.StringBuilder
for ($i = 1; $i -le 1100; $i++) {
    [void]$sb.AppendLine("dfn f$i(a: Int) -> Int:")
    [void]$sb.AppendLine("    return a + $i")
}
[void]$sb.AppendLine('println(f1(1))')
Set-Content -Encoding ASCII $big -Value $sb.ToString()
$bigOut = Join-Path $work 'big.exe'
CleanCache
& $Velo build $big -o $bigOut | Out-Null
Assert ($LASTEXITCODE -eq 0) "large program miss build succeeds"
Assert ((& $bigOut | Out-String).Trim() -eq '2') "large program output correct"
Assert ((CacheFiles) -gt 0) "large program populates incremental cache"
$sw = [Diagnostics.Stopwatch]::StartNew()
& $Velo build $big -o $bigOut | Out-Null
$sw.Stop()
Assert ($LASTEXITCODE -eq 0) "large program cache hit build succeeds"
Assert ($sw.Elapsed.TotalMilliseconds -lt 200) "large program hit is fast ($([math]::Round($sw.Elapsed.TotalMilliseconds,1)) ms)"

# 3. Multi-module default hybrid output matches normal, including new root variant.
$mod = Join-Path $work 'mod.velo'
$msb = New-Object System.Text.StringBuilder
for ($i = 1; $i -le 1050; $i++) {
    [void]$msb.AppendLine("dfn m$i(a: Int) -> Int:")
    [void]$msb.AppendLine("    return a + $i")
}
[void]$msb.AppendLine('dfn base() -> Int:')
[void]$msb.AppendLine('    return m1(1)')
Set-Content -Encoding ASCII $mod -Value $msb.ToString()
$root1 = Join-Path $work 'root1.velo'
$root2 = Join-Path $work 'root2.velo'
Set-Content -Encoding ASCII $root1 -Value @'
import "mod.velo"
println(base())
'@
Set-Content -Encoding ASCII $root2 -Value @'
import "mod.velo"
println(base())
println("extra")
'@
$outN = Join-Path $work 'root1-normal.exe'
$outI = Join-Path $work 'root1-inc.exe'
$outR2 = Join-Path $work 'root2-inc.exe'
$outR2N = Join-Path $work 'root2-normal.exe'
& $Velo build $root1 -o $outN | Out-Null
$normal1 = (& $outN | Out-String)
CleanCache
& $Velo build $root1 -o $outI | Out-Null
Assert ($LASTEXITCODE -eq 0) "multi-module default build succeeds"
$inc1 = (& $outI | Out-String)
Assert ($normal1 -eq $inc1) "multi-module default output matches normal"
& $Velo build $root2 -o $outR2 | Out-Null
Assert ($LASTEXITCODE -eq 0) "variant root default build succeeds"
& $Velo build $root2 -o $outR2N | Out-Null
$rInc = (& $outR2 | Out-String)
$rNormal = (& $outR2N | Out-String)
Assert ($rInc -eq $rNormal) "variant default output matches normal"
Assert ($rInc -match 'extra') "variant output contains new line"

# 4. Selective module-unit cache is now part of the default hybrid path.
CleanCache
$sel1 = Join-Path $work 'sel1.exe'
$sel2 = Join-Path $work 'sel2.exe'
& $Velo build $root1 -o $sel1 | Out-Null
Assert ($LASTEXITCODE -eq 0) "default selective build succeeds"
$unitFiles = @(Get-ChildItem (Join-Path $cache 'units') -Filter 'uc*.velounit' -ErrorAction SilentlyContinue)
Assert ($unitFiles.Count -ge 1) "dependency unit cached ($($unitFiles.Count) file(s))"
& $Velo build $root2 -o $sel2 | Out-Null
Assert ($LASTEXITCODE -eq 0) "default variant build succeeds with cached dependency"
$selOut = (& $sel2 | Out-String)
Assert ($selOut -eq $rNormal) "default selective output matches normal"
Assert ((Get-FileHash $sel2).Hash -eq (Get-FileHash $outR2N).Hash) "default selective binary matches normal"

# 5. clean removes cache.
CleanCache
Assert (-not (Test-Path $cache)) "velocodex clean removes cache dir"

Write-Host "incremental test suite: PASS"

