# Standalone AC-only speed matrix for Fastel-4b (CLI engine, CUDA).
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File D:\Fastel\training\eval_speed_matrix.ps1 [gguf]
param([string]$Gguf = 'D:\Fastel\training\dist-fastel-4b-unc\fastel-4b-unc-Q4_K_M.gguf')
$ErrorActionPreference = 'Continue'
$battery = Get-CimInstance Win32_Battery | Select-Object -First 1
if ($null -eq $battery -or $battery.BatteryStatus -ne 2) {
  Write-Output "NOT_ON_AC: BatteryStatus=$($battery.BatteryStatus). Plug in the AC adapter first."
  exit 2
}
$cli = 'D:\Fastel\build\engine-win-cuda\bin\fastel_cli.exe'
$out = 'D:\Fastel\training\speed_matrix.log'
if (Test-Path $out) { Remove-Item -LiteralPath $out }
$configs = @(
  @{ name = 'baseline_spec4_f16'; args = @('--spec', '4', '--kv', 'f16') },
  @{ name = 'spec0_f16';          args = @('--spec', '0', '--kv', 'f16') },
  @{ name = 'spec8_f16';          args = @('--spec', '8', '--kv', 'f16') },
  @{ name = 'spec4_kv_q8_0';      args = @('--spec', '4', '--kv', 'q8_0') },
  @{ name = 'spec4_fa_on';        args = @('--spec', '4', '--kv', 'f16', '--fa', 'on') }
)
foreach ($c in $configs) {
  Write-Output "=== $($c.name) ===" | Tee-Object -FilePath $out -Append
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  $extra = $c.args
  & $cli bench $Gguf --tokens 128 --ctx 4096 @extra 2>&1 |
    Where-Object { $_ -match 'time to 1st|decode |prefill |peak rss|ngram spec|error|failed|cannot' } |
    Tee-Object -FilePath $out -Append
  Write-Output ("  wall_s={0:N1} exit={1}" -f $sw.Elapsed.TotalSeconds, $LASTEXITCODE) | Tee-Object -FilePath $out -Append
}
Write-Output "SPEED_MATRIX_DONE -> $out"
