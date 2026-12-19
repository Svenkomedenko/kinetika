<#
.SYNOPSIS
  Kinetika: setup, build and install for Meta Quest 3S (Windows PowerShell).
.EXAMPLE
  .\Tools\quest.ps1 -Step all -Unity "C:\Program Files\Unity\Hub\Editor\6000.0.XXf1\Editor\Unity.exe"
  .\Tools\quest.ps1 -Step build -Development
#>
param(
    [ValidateSet("packages", "configure", "build", "install", "all")]
    [string]$Step = "all",
    [string]$Unity = $env:UNITY_EXE,
    [switch]$Development,
    [switch]$WithMetaSdk
)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Apk = Join-Path $Root "Builds\Android\Kinetika.apk"
New-Item -ItemType Directory -Force -Path (Join-Path $Root "Logs") | Out-Null

function Invoke-Unity([string]$Method, [string]$Log, [string[]]$Extra = @()) {
    if (-not $Unity -or -not (Test-Path $Unity)) { throw "Unity.exe not found. Pass -Unity or set UNITY_EXE." }
    $logPath = Join-Path $Root "Logs\$Log"
    $unityArgs = @("-batchmode", "-projectPath", "`"$Root`"", "-buildTarget", "Android", "-executeMethod", $Method, "-logFile", "`"$logPath`"") + $Extra
    Write-Host ">> Unity $Method  (log: $logPath)"
    $p = Start-Process -FilePath $Unity -ArgumentList $unityArgs -Wait -PassThru -NoNewWindow
    if ($p.ExitCode -ne 0) { throw "Unity step failed ($Method), exit code $($p.ExitCode). See $logPath" }
}

if ($Step -in "packages", "all") {
    $extra = @(); if ($WithMetaSdk) { $extra += "-withMetaSdk" }
    Invoke-Unity "Kinetika.EditorBootstrap.PackageInstaller.InstallFromCommandLine" "setup-packages.log" $extra
}
if ($Step -in "configure", "all") {
    Invoke-Unity "Kinetika.EditorTools.XR.ProjectConfigurator.ConfigureFromCommandLine" "setup-configure.log"
}
if ($Step -in "build", "all") {
    $extra = @(); if ($Development) { $extra += "-development" }
    Invoke-Unity "Kinetika.EditorTools.BuildScript.BuildQuestAPK" "build.log" $extra
}
if ($Step -in "install", "all") {
    adb devices
    adb install -r "$Apk"; if ($LASTEXITCODE -ne 0) { throw "adb install failed" }
    adb shell am start -n com.kinetika.vrsandbox/com.unity3d.player.UnityPlayerActivity
    Write-Host "Logs: adb logcat -s Unity"
}
