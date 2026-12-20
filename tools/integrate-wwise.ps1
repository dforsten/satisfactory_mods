param(
    [string]$ProjectPath = "D:\branches\SML_Workspace\FactoryGame.uproject",
    [string]$SdkVersion = "2025.1.6.9117",
    [string]$IntegrationVersion = "2025.1.6.4248",
    [switch]$IncludeLinuxServer
)

$ErrorActionPreference = "Stop"
$WwiseCli = Join-Path $PSScriptRoot "wwise-cli.exe"

if (-not (Test-Path $WwiseCli)) {
    throw "wwise-cli.exe not found at $WwiseCli"
}
if (-not (Test-Path $ProjectPath)) {
    throw "FactoryGame.uproject not found at $ProjectPath"
}

$ueBuildsKey = "HKCU:\Software\Epic Games\Unreal Engine\Builds"
if (-not (Test-Path $ueBuildsKey)) {
    throw "Unreal Engine 5.6.1-CSS is not installed/registered in '$ueBuildsKey' yet. Install UnrealEngine-CSS-Editor-Win64.exe first, then re-run this script (your Wwise SDK download is already cached!)."
}

if (-not $env:WWISE_EMAIL) {
    $env:WWISE_EMAIL = Read-Host "Enter your Audiokinetic (Wwise) account email"
}
if (-not $env:WWISE_PASSWORD) {
    $sec = Read-Host "Enter your Audiokinetic (Wwise) account password" -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try {
        $env:WWISE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

$filters = @(
    "--filter", "Packages=SDK",
    "--filter", "DeploymentPlatforms=Windows_vc160",
    "--filter", "DeploymentPlatforms=Windows_vc170",
    "--filter", "DeploymentPlatforms="
)
if ($IncludeLinuxServer) {
    $filters += @("--filter", "DeploymentPlatforms=Linux")
}

$cachedSdkDir = Join-Path $env:LOCALAPPDATA "wwise-cli\wwise\$SdkVersion\SDK"
if (Test-Path $cachedSdkDir) {
    Write-Host "Wwise SDK $SdkVersion already cached at $cachedSdkDir — skipping SDK download." -ForegroundColor Green
} else {
    Write-Host "Downloading Wwise SDK $SdkVersion..." -ForegroundColor Cyan
    & $WwiseCli download --sdk-version $SdkVersion @filters
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host "Integrating Wwise UE plugin ($IntegrationVersion) into $ProjectPath..." -ForegroundColor Cyan
& $WwiseCli integrate-ue --integration-version $IntegrationVersion --project $ProjectPath
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "Wwise $SdkVersion integrated into $ProjectPath!" -ForegroundColor Green
