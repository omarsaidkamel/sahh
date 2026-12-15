$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$manifest = Get-Content 'sahh/pubspec.yaml' -Raw
$version = [regex]::Match($manifest, '(?m)^version:\s*([^+\s]+)').Groups[1].Value
if (-not $version) { throw 'Missing application version' }
$bundle = 'sahh/build/windows/x64/runner/Release'
if (-not (Test-Path "$bundle/smart_language.exe")) { throw 'Build Windows first' }
if (-not (Test-Path LICENSE)) { throw 'Choose a license before publishing' }
New-Item -ItemType Directory -Force dist | Out-Null
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
try {
    $app = Join-Path $stage 'Sahh'
    New-Item -ItemType Directory -Force $app | Out-Null
    Copy-Item "$bundle/*" $app -Recurse
    Copy-Item LICENSE, README.md $app
    $flutterRoot = Split-Path (Split-Path (Get-Command flutter).Source)
    $licenses = Join-Path $app 'licenses'
    New-Item -ItemType Directory -Force "$licenses/flutter-engine" | Out-Null
    Copy-Item "$flutterRoot/LICENSE" "$licenses/Flutter-LICENSE"
    Get-ChildItem "$flutterRoot/bin/cache/artifacts/engine/windows-x64*" -Directory | ForEach-Object {
        $target = Join-Path "$licenses/flutter-engine" $_.Name
        New-Item -ItemType Directory -Force $target | Out-Null
        Get-ChildItem "$($_.FullName)/LICENSE*" -File | Copy-Item -Destination $target
    }
    # Include the redistributable CRT DLLs permitted for app-local deployment.
    $vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
    $installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $installation) { throw 'Visual C++ build tools not found' }
    $crt = Get-ChildItem "$installation/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT" -Directory | Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $crt) { throw 'Visual C++ redistributable DLLs not found' }
    Copy-Item "$($crt.FullName)/*.dll" $app
    Compress-Archive -Path $app -DestinationPath "dist/Sahh-$version-windows-x64.zip" -Force
} finally {
    if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
}
