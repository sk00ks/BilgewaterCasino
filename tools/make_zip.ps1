# Friends' zip: powershell -ExecutionPolicy Bypass -File tools\make_zip.ps1 [-Root <project folder>]
# Writes dist\GallywixEmporium-<version>.zip: the addon folder plus "READ ME FIRST - Gallywix Emporium.md" and the guide PDF.
# -Root defaults to the folder above tools\. A relative -Root (like "." or "..") is fine.
param([string]$Root)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }
$Root = (Resolve-Path -LiteralPath $Root).ProviderPath.TrimEnd('\')
# A project zip unpacked with Windows "Extract All" lands one folder deeper: step into it.
if (-not (Test-Path -LiteralPath "$Root\GallywixEmporium\GallywixEmporium.toc") -and (Test-Path -LiteralPath "$Root\GallywixEmporium-Project\GallywixEmporium\GallywixEmporium.toc")) {
  $Root = "$Root\GallywixEmporium-Project"
}
$toc = "$Root\GallywixEmporium\GallywixEmporium.toc"
$readme = "$Root\FRIENDS_GUIDE.md"
$pdf = "$Root\docs\Gallywix Emporium Guide.pdf"
foreach ($f in @($toc, $readme, $pdf)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "make_zip: missing $f (is -Root the project folder, the one holding GallywixEmporium\, docs\ and tools\?)" }
}
$m = Select-String -LiteralPath $toc -Pattern '^## Version: (.+)$' | Select-Object -First 1
if (-not $m) { throw "make_zip: no '## Version:' line in $toc" }
$ver = $m.Matches[0].Groups[1].Value.Trim()
$stage = Join-Path $env:TEMP "gk_zip_stage"
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -Confirm:$false }
New-Item -ItemType Directory -Force "$stage\GallywixEmporium" | Out-Null
robocopy "$Root\GallywixEmporium" "$stage\GallywixEmporium" /E /XF load_long.txt /NJH /NJS /NDL /NP /NFL | Out-Null
if ($LASTEXITCODE -ge 8) { throw "make_zip: robocopy failed (exit $LASTEXITCODE)" }
Copy-Item -LiteralPath $readme "$stage\READ ME FIRST - Gallywix Emporium.md"
Copy-Item -LiteralPath $pdf "$stage\Gallywix Emporium Guide.pdf"
New-Item -ItemType Directory -Force "$Root\dist" | Out-Null
$zip = "$Root\dist\GallywixEmporium-$ver.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force -Confirm:$false }
# tar.exe (built into Windows 10+) writes standard forward-slash paths. Compress-Archive on
# Windows PowerShell 5.1 writes backslashes, which Mac and some Linux unzippers mangle.
$tar = "$env:SystemRoot\System32\tar.exe"
if (-not (Test-Path -LiteralPath $tar)) { throw "make_zip: $tar not found (needs Windows 10 1803 or later)" }
Push-Location $stage
try {
  & $tar -a -c -f $zip GallywixEmporium "READ ME FIRST - Gallywix Emporium.md" "Gallywix Emporium Guide.pdf"
  if ($LASTEXITCODE -ne 0) { throw "make_zip: tar.exe failed (exit $LASTEXITCODE)" }
} finally { Pop-Location }
"{0}  {1:N1} MB" -f $zip, ((Get-Item -LiteralPath $zip).Length / 1MB)
