<#
.SYNOPSIS
    Builds the executable and installer for PowerShell IT Support Toolkit.
#>

$Version = "1.0.0"

$ErrorActionPreference = 'Stop'
$ScriptDir = $PSScriptRoot

Write-Host "Starting build for version $Version..."

# Create necessary directories
$BuildDir = Join-Path $ScriptDir "build"
$AppDir = Join-Path $BuildDir "Application"
$ReleaseDir = Join-Path $ScriptDir "release"

# 1. Clean staging directory completely
if (Test-Path $AppDir) {
    Write-Host "Cleaning previous staging directory..."
    Remove-Item -Path $AppDir -Recurse -Force
}

foreach ($dir in @($BuildDir, $AppDir, $ReleaseDir)) {
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir | Out-Null
    }
}

# 1. Convert PNG to ICO
$pngPath = Join-Path $ScriptDir "assets\IT-Toolkit.png"
$icoPath = Join-Path $BuildDir "IT-Toolkit.ico"

if (-not (Test-Path $pngPath)) {
    throw "Source icon not found at: $pngPath"
}

if (-not (Test-Path $icoPath)) {
    Write-Host "Converting icon to .ico..."
    Add-Type -AssemblyName System.Drawing
    $img = [System.Drawing.Image]::FromFile($pngPath)
    $bitmap = New-Object System.Drawing.Bitmap($img, 256, 256)
    $icoPathStream = [System.IO.File]::Create($icoPath)
    $icon = [System.Drawing.Icon]::FromHandle($bitmap.GetHicon())
    $icon.Save($icoPathStream)
    $icoPathStream.Dispose()
    $icon.Dispose()
    $bitmap.Dispose()
    $img.Dispose()
}

# 2. Generate AssemblyInfo.cs
$assemblyInfoPath = Join-Path $ScriptDir "src\AssemblyInfo.cs"
$assemblyInfoContent = @"
using System.Reflection;

[assembly: AssemblyTitle("PowerShell IT Support Toolkit")]
[assembly: AssemblyDescription("PowerShell IT Support Toolkit")]
[assembly: AssemblyCompany("itsjoxdev")]
[assembly: AssemblyProduct("PowerShell IT Support Toolkit")]
[assembly: AssemblyCopyright("Copyright © itsjoxdev")]
[assembly: AssemblyVersion("$Version.0")]
[assembly: AssemblyFileVersion("$Version.0")]
"@
Set-Content -Path $assemblyInfoPath -Value $assemblyInfoContent -Force

# 3. Compile C# Executable
Write-Host "Compiling executable..."
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) {
    $csc = "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}

if (-not (Test-Path $csc)) {
    throw "Could not find csc.exe. Please ensure .NET Framework is installed."
}

$exeSource = Join-Path $ScriptDir "src\IT-Toolkit.cs"
$exeTarget = Join-Path $AppDir "IT-Toolkit.exe"

$cscArgs = @(
    "/target:winexe",
    "/out:`"$exeTarget`"",
    "/win32icon:`"$icoPath`"",
    "`"$exeSource`"",
    "`"$assemblyInfoPath`""
)

$process = Start-Process -FilePath $csc -ArgumentList $cscArgs -Wait -NoNewWindow -PassThru
if ($process.ExitCode -ne 0) {
    throw "Compilation failed!"
}

# 4. Stage Application Files
Write-Host "Staging files..."
Copy-Item -Path (Join-Path $ScriptDir "scripts") -Destination $AppDir -Recurse -Force
Copy-Item -Path (Join-Path $ScriptDir "docs") -Destination $AppDir -Recurse -Force

$AppAssetsDir = Join-Path $AppDir "assets"
New-Item -ItemType Directory -Path $AppAssetsDir | Out-Null
Copy-Item -Path (Join-Path $ScriptDir "assets\branding") -Destination $AppAssetsDir -Recurse -Force

# Validate staging structure
Write-Host "Validating staging structure..."
$expectedFiles = @(
    (Join-Path $AppDir "IT-Toolkit.exe"),
    (Join-Path $AppDir "scripts\IT-Toolkit.ps1"),
    (Join-Path $AppDir "scripts\common\Common.psm1"),
    (Join-Path $AppDir "docs\installation.md"),
    (Join-Path $AppDir "assets\branding\itsjoxdev-logo.txt")
)

foreach ($file in $expectedFiles) {
    if (-not (Test-Path $file)) {
        throw "Validation failed: Missing expected file $file"
    }
}

$invalidDirs = @(
    (Join-Path $AppDir "scripts\scripts"),
    (Join-Path $AppDir "docs\docs")
)

foreach ($dir in $invalidDirs) {
    if (Test-Path $dir) {
        throw "Validation failed: Invalid recursive duplication found at $dir"
    }
}

# 5. Compile Installer with Inno Setup
Write-Host "Compiling installer..."
$iscc = "C:\Program Files (x86)\Inno Setup 6\iscc.exe"
if (-not (Test-Path $iscc)) {
    Write-Host "WARNING: Inno Setup 6 not found at $iscc."
    Write-Host "The application was packaged successfully to .\build\Application, but the installer could not be generated."
    exit
}

$issScript = Join-Path $ScriptDir "installer.iss"
$isccArgs = @(
    "/DMyAppVersion=$Version",
    "`"$issScript`""
)

$process = Start-Process -FilePath $iscc -ArgumentList $isccArgs -Wait -NoNewWindow -PassThru
if ($process.ExitCode -ne 0) {
    throw "Installer generation failed!"
}

Write-Host "Build complete! Installer is located in .\release"
