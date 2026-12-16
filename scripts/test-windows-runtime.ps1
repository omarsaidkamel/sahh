param(
    [ValidatePattern('^v[0-9]+\.[0-9]+\.[0-9]+$')]
    [string]$Tag = 'v2.0.1',
    [string]$ArchivePath,
    [string]$OutputDirectory = (Join-Path $PWD 'runtime-results/windows')
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutputDirectory | Out-Null
$OutputDirectory = (Resolve-Path $OutputDirectory).Path
if (Get-Command flutter, dart -ErrorAction SilentlyContinue) {
    throw 'Runtime test machine must not have Flutter or Dart on PATH'
}
$checksumVerified = $false
if ($ArchivePath) {
    $zip = (Resolve-Path $ArchivePath).Path
    if ((Split-Path $zip -Leaf) -notmatch '^Sahh-([0-9]+\.[0-9]+\.[0-9]+)-windows-x64\.zip$') { throw 'Invalid archive name' }
    $Tag = "v$($Matches[1])"
} else {
    $version = $Tag.Substring(1)
    $asset = "Sahh-$version-windows-x64.zip"
    $base = "https://github.com/omarsaidkamel/sahh/releases/download/$Tag"
    $zip = Join-Path $OutputDirectory $asset
    Invoke-WebRequest "$base/$asset" -OutFile $zip
    Invoke-WebRequest "$base/SHA256SUMS.txt" -OutFile "$OutputDirectory/SHA256SUMS.txt"
    $expected = (Get-Content "$OutputDirectory/SHA256SUMS.txt" | Where-Object { $_.EndsWith($asset) }).Split(' ', [StringSplitOptions]::RemoveEmptyEntries)[0]
    if ((Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
        throw 'Published Windows ZIP checksum mismatch'
    }
    $checksumVerified = $true
}
$install = Join-Path $OutputDirectory 'extracted'
Expand-Archive $zip -DestinationPath $install -Force
$app = Join-Path $install 'Sahh'
$profile = Join-Path $OutputDirectory 'profile'
New-Item -ItemType Directory -Force "$profile/Roaming", "$profile/Local", "$profile/Temp" | Out-Null

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class RuntimeWindows {
  public delegate bool EnumCallback(IntPtr handle, IntPtr parameter);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumCallback callback, IntPtr parameter);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr handle, out uint processId);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr handle);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr handle, out Rect rectangle);
  [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr handle, uint message, IntPtr wparam, IntPtr lparam, uint flags, uint timeout, out IntPtr result);
  [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
}
'@
$report = [ordered]@{
    tag = $Tag
    os = [Environment]::OSVersion.VersionString
    sdkInstalledByTest = $false
    publishedChecksumVerified = $checksumVerified
    archiveSha256 = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    executable = (Join-Path $app 'smart_language.exe')
    started = $false
    firstFrameWindowVisible = $false
    runtimeLibrariesAppLocal = $false
    applicationErrors = @()
}
$process = $null
try {
    $start = [Diagnostics.ProcessStartInfo]::new($report.executable)
    $start.WorkingDirectory = $profile
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.Environment['PATH'] = "$env:SystemRoot/System32;$env:SystemRoot"
    $start.Environment['APPDATA'] = "$profile/Roaming"
    $start.Environment['LOCALAPPDATA'] = "$profile/Local"
    $start.Environment['TEMP'] = "$profile/Temp"
    $start.Environment['TMP'] = "$profile/Temp"
    foreach ($key in @($start.Environment.Keys)) {
        if ($key -match 'FLUTTER|DART|PUB_CACHE|VSINSTALLDIR|VCINSTALLDIR') { $start.Environment.Remove($key) | Out-Null }
    }
    $process = [Diagnostics.Process]::Start($start)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $report.started = $true
    $script:runtimeWindow = [IntPtr]::Zero
    $deadline = [DateTime]::UtcNow.AddSeconds(45)
    while ([DateTime]::UtcNow -lt $deadline) {
        $process.Refresh()
        if ($process.HasExited) { throw "Application exited before its first frame, code $($process.ExitCode)" }
        [RuntimeWindows]::EnumWindows({
            param($handle, $parameter)
            [uint32]$owner = 0
            [RuntimeWindows]::GetWindowThreadProcessId($handle, [ref]$owner) | Out-Null
            if ($owner -eq $process.Id -and [RuntimeWindows]::IsWindowVisible($handle)) {
                $script:runtimeWindow = $handle
                return $false
            }
            return $true
        }, [IntPtr]::Zero) | Out-Null
        if ($script:runtimeWindow -ne [IntPtr]::Zero) { break }
        Start-Sleep -Milliseconds 250
    }
    if ($script:runtimeWindow -eq [IntPtr]::Zero) { throw 'No visible application window after 45 seconds' }
    $report.firstFrameWindowVisible = $true
    Start-Sleep -Seconds 5
    $process.Refresh()
    if ($process.HasExited) { throw 'Application crashed after showing its first frame' }
    $modules = @($process.Modules | ForEach-Object { [ordered]@{ name = $_.ModuleName; path = $_.FileName } })
    $modules | ConvertTo-Json -Depth 5 | Set-Content "$OutputDirectory/modules.json"
    $appPrefix = [IO.Path]::GetFullPath($app) + [IO.Path]::DirectorySeparatorChar
    foreach ($module in $modules) {
        if ($module.path -notlike "$appPrefix*" -and $module.path -notlike "$env:SystemRoot\*") {
            throw "Unexpected external runtime dependency: $($module.path)"
        }
        if ($module.name -match '^(msvcp[0-9]|vcruntime[0-9]|concrt[0-9])' -and $module.name -notin @('msvcp_win.dll', 'msvcp110_win.dll') -and $module.path -notlike "$appPrefix*") {
            throw "Visual C++ DLL was borrowed from the test machine: $($module.path)"
        }
    }
    foreach ($required in @('flutter_windows.dll', 'smart_keyboard_windows_plugin.dll', 'msvcp140.dll', 'vcruntime140.dll')) {
        if (-not ($modules | Where-Object { $_.name -eq $required -and $_.path -like "$appPrefix*" })) {
            throw "Required app-local module was not loaded: $required"
        }
    }
    $report.runtimeLibrariesAppLocal = $true
    $rect = [RuntimeWindows+Rect]::new()
    [RuntimeWindows]::GetWindowRect($script:runtimeWindow, [ref]$rect) | Out-Null
    $bitmap = [Drawing.Bitmap]::new($rect.Right - $rect.Left, $rect.Bottom - $rect.Top)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bitmap.Size)
        $bitmap.Save("$OutputDirectory/window.png", [Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $bitmap.Dispose() }
    $element = [Windows.Automation.AutomationElement]::FromHandle($script:runtimeWindow)
    $nodes = $element.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
    # Flutter enables its semantic tree after an MSAA query; query the native view
    # and allow the resulting Dart frame to arrive before collecting UIA nodes.
    foreach ($node in $nodes) {
        $nativeHandle = $node.Current.NativeWindowHandle
        if ($nativeHandle -ne 0) {
            $ignored = [IntPtr]::Zero
            [RuntimeWindows]::SendMessageTimeout([IntPtr]$nativeHandle, 0x003D, [IntPtr]::Zero, [IntPtr](-4), 2, 2000, [ref]$ignored) | Out-Null
        }
    }
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        Start-Sleep -Milliseconds 250
        $nodes = $element.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
        if ($nodes.Count -gt 2) { break }
    }
    $nodes | ForEach-Object { [ordered]@{ name = $_.Current.Name; type = $_.Current.ControlType.ProgrammaticName } } | ConvertTo-Json -Depth 5 | Set-Content "$OutputDirectory/accessibility.json"
    Write-Host ('Accessible controls: ' + (($nodes | ForEach-Object { $_.Current.Name }) | ConvertTo-Json -Compress))
    Add-Type -Path (Join-Path $PSScriptRoot '../test/runtime/windows/SelectionTarget.cs')
    try {
        [SelectionTarget]::Start()
        Write-Host ('Windows target preflight: ' + [SelectionTarget]::PrepareAndDiagnose())
        [SelectionTarget]::Correct()
        $deadline = [DateTime]::UtcNow.AddSeconds(10)
        while ([SelectionTarget]::Text() -ne 'السلام عليكم' -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 100 }
        if ([SelectionTarget]::Text() -ne 'السلام عليكم') { throw "External English-to-Arabic correction failed: $([SelectionTarget]::Text()); $([SelectionTarget]::Diagnose())" }
        [SelectionTarget]::SelectAll()
        [SelectionTarget]::Correct()
        $deadline = [DateTime]::UtcNow.AddSeconds(10)
        while ([SelectionTarget]::Text() -ne 'hgsghl ugd;l' -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 100 }
        if ([SelectionTarget]::Text() -ne 'hgsghl ugd;l') { throw 'External Arabic-to-English correction failed' }
        [SelectionTarget]::ClearSelection()
        $clipboardBeforeEmptySelection = [SelectionTarget]::ClipboardText()
        [SelectionTarget]::Correct()
        Start-Sleep -Seconds 1
        if ([SelectionTarget]::Text() -ne 'hgsghl ugd;l') { throw 'A shortcut without selection changed external text' }
        if ([SelectionTarget]::ClipboardText() -ne $clipboardBeforeEmptySelection) { throw 'A shortcut without selection changed the clipboard' }
        $report.selectedTextCorrectionBothDirections = $true
        $report.emptySelectionSafe = $true
    } finally { [SelectionTarget]::Stop() }
    $startup = "$profile/Local/Sahh/startup.log"
    if (Test-Path $startup) {
        Copy-Item $startup "$OutputDirectory/startup.log"
        if ((Get-Item $startup).Length -gt 0) { throw 'Application reported startup errors; inspect startup.log' }
    }
    $report.passed = $true
} catch {
    $report.passed = $false
    $report.applicationErrors = @($_.ToString())
    throw
} finally {
    if ($process) {
        if (-not $process.HasExited) { $process.Kill($true); $process.WaitForExit() }
        $stdout.GetAwaiter().GetResult() | Set-Content "$OutputDirectory/stdout.log"
        $stderr.GetAwaiter().GetResult() | Set-Content "$OutputDirectory/stderr.log"
        $process.Dispose()
    }
    $report | ConvertTo-Json -Depth 6 | Set-Content "$OutputDirectory/report.json"
    Write-Host ($report | ConvertTo-Json -Depth 6 -Compress)
}
