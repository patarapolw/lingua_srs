<#
.SYNOPSIS
Builds the Windows release and packages it as
build\windows\LinguaSRS-<version>-windows-x64.zip (docs/release.md, #483).

.DESCRIPTION
Run from the repository root, in 64-bit PowerShell:

  powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1

It runs `flutter clean` first, since icons added since the last build
otherwise ship blank (#124), then `flutter build windows --release` with
GIT_DESCRIBE and GIT_BRANCH, so About in Settings shows the commit and
branch (none on a tag checked out for a release). It never passes
env.json: release builds leave sync out.

The zip holds one folder, LinguaSRS: lingua_srs.exe with its DLLs and data,
and the Visual C++ runtime DLLs, so the app starts on a PC without the
Visual C++ Redistributable. The version comes from pubspec.yaml; the update
check finds the zip on a release by its `-windows-x64.zip` ending
(lib/services/update/update_check.dart).

Prints the zip's path and its SHA-256, for the release notes.

.PARAMETER NoClean
Skip `flutter clean`, for a fresh checkout such as CI's.

.PARAMETER NoBuild
Package the existing release build without building again.
#>
param(
  [switch]$NoClean,
  [switch]$NoBuild
)

$ErrorActionPreference = 'Stop'

# In 32-bit PowerShell, System32 is redirected to SysWOW64, whose runtime
# DLLs are 32-bit and would stop the 64-bit app from starting.
if (-not [Environment]::Is64BitProcess) {
  throw 'Run this from 64-bit PowerShell.'
}

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Invoke-Checked([string]$Command, [string[]]$Arguments) {
  & $Command @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "$Command $($Arguments -join ' ') failed with exit code $LASTEXITCODE."
  }
}

$match = Select-String -Path pubspec.yaml -Pattern '^version:\s*(\d+\.\d+\.\d+)' |
  Select-Object -First 1
if (-not $match) {
  throw 'pubspec.yaml has no "version: x.y.z" line.'
}
$version = $match.Matches[0].Groups[1].Value

if (-not $NoBuild) {
  if (-not $NoClean) {
    Invoke-Checked 'flutter' @('clean')
  }
  $describe = (& git describe --tags --always --dirty | Out-String).Trim()
  if ($LASTEXITCODE -ne 0) {
    throw 'git describe failed.'
  }
  if ($describe.EndsWith('-dirty')) {
    # About would show "-dirty": say which files differ from the commit.
    Write-Warning 'Uncommitted changes; About will show -dirty:'
    & git status --short
  }
  # Empty on a detached HEAD, such as the release's tag checked out.
  $branch = (& git branch --show-current | Out-String).Trim()
  Invoke-Checked 'flutter' @(
    'build', 'windows', '--release', "--dart-define=GIT_DESCRIBE=$describe",
    "--dart-define=GIT_BRANCH=$branch"
  )
}

$release = Join-Path $root 'build\windows\x64\runner\Release'
if (-not (Test-Path (Join-Path $release 'lingua_srs.exe'))) {
  throw "No release build in ${release}."
}

$staging = Join-Path $root 'build\windows\package'
$app = Join-Path $staging 'LinguaSRS'
if (Test-Path $staging) {
  Remove-Item $staging -Recurse -Force
}
New-Item -ItemType Directory -Path $app | Out-Null
Copy-Item -Path (Join-Path $release '*') -Destination $app -Recurse

$system32 = Join-Path $env:SystemRoot 'System32'
foreach ($dll in @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll')) {
  $source = Join-Path $system32 $dll
  if (-not (Test-Path $source)) {
    throw "$dll is missing from ${system32}: install the Visual C++ Redistributable (x64)."
  }
  Copy-Item $source $app
}

$zip = Join-Path $root "build\windows\LinguaSRS-$version-windows-x64.zip"
if (Test-Path $zip) {
  Remove-Item $zip -Force
}
# Not Compress-Archive: in Windows PowerShell 5.1 it names entries with
# backslashes (LinguaSRS\data\app.so), which the zip format doesn't allow and
# some unzip tools extract as flat file names. Name them with '/'.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
try {
  foreach ($file in Get-ChildItem $app -Recurse -File -Force) {
    $name = 'LinguaSRS/' +
      $file.FullName.Substring($app.Length + 1).Replace('\', '/')
    [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
      $archive, $file.FullName, $name, 'Optimal')
  }
} finally {
  $archive.Dispose()
}

Write-Output $zip
Write-Output "SHA-256: $((Get-FileHash $zip -Algorithm SHA256).Hash.ToLower())"
