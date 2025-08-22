<#
.SYNOPSIS
    Batch converts .HEIC photos to JPG/JPEG on Windows, optionally removes paired .MP4 (iPhone Live Photo),
    and deletes the original .HEIC after a successful conversion.

.DESCRIPTION
    This script scans a target folder (optionally including subfolders) for .heic files and converts each
    to .jpg/.jpeg using ImageMagick (magick.exe). If a .mp4 with the same base name exists (iPhone Live Photo),
    it will be deleted. The original .heic is deleted only after the new image is created correctly.
    The script can attempt to install required software (ImageMagick and HEIF Image Extensions) using winget.

.PARAMETER Folder
    The folder containing your photos. Use quotes if the path contains spaces.

.PARAMETER Recurse
    Process subfolders recursively.

.PARAMETER OutputExt
    Output image extension: 'jpg' (default) or 'jpeg'.

.PARAMETER AutoInstall
    Try to install required software via winget if it is missing.

.PARAMETER DryRun
    Simulation mode. Shows what WOULD happen without making any changes.
    In DryRun mode, the script will NOT install software, convert files, or delete anything.

.PARAMETER Quality
    JPEG quality (1-100). Default is 92. Lower means smaller file, higher means larger file.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Convert-Heic.ps1 -Folder "D:\Photos" -Recurse -OutputExt jpg -AutoInstall -Quality 85

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Convert-Heic.ps1 -Folder "D:\Photos" -DryRun

.NOTES
    Author: Miguel CM & ChatGPT
    License: MIT
    Tested on: Windows 11 + PowerShell 5/7
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Folder,

    [switch]$Recurse,

    [ValidateSet('jpg','jpeg')]
    [string]$OutputExt = 'jpg',

    [switch]$AutoInstall,

    [switch]$DryRun,

    [ValidateRange(1,100)]
    [int]$Quality = 92
)

# If no Folder provided, print the embedded help block without relying on Get-Help and exit.
if (-not $PSBoundParameters.ContainsKey('Folder')) {
    try {
        $raw = Get-Content -Path $MyInvocation.MyCommand.Path -Raw -ErrorAction Stop
        if ($raw -match '(?s)<#(.*?)#>') {
            $help = $matches[1].Trim()
            Write-Host ""
            Write-Host "================= SCRIPT HELP =================" -ForegroundColor Cyan
            Write-Host $help
            Write-Host "===============================================" -ForegroundColor Cyan
        } else {
            Write-Host "Help block not found. Please open the script in a text editor to read the header help."
        }
    } catch {
        Write-Host "Unable to read script content for help: $($_.Exception.Message)"
    }
    exit
}

function Test-Command {
    param([string]$Name)
    return [bool](Get-Command -Name $Name -ErrorAction SilentlyContinue)
}

function Ensure-Winget {
    if (-not (Test-Command 'winget')) {
        Write-Warning "winget is not available. Please install 'App Installer' from Microsoft Store."
        return $false
    }
    return $true
}

function Ensure-ImageMagick {
    if (Test-Command 'magick.exe') { return $true }

    if ($AutoInstall -and -not $DryRun -and (Ensure-Winget)) {
        Write-Host "Installing ImageMagick via winget (quiet)..." -ForegroundColor Cyan
        try {
            winget install --id ImageMagick.ImageMagick -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
        } catch {
            Write-Warning "winget install for ImageMagick failed: $($_.Exception.Message)"
        }
    }

    if (Test-Command 'magick.exe') { return $true }

    if (-not $DryRun) {
        Write-Warning "ImageMagick (magick.exe) not found after installation attempt."
        Write-Host "Please install it manually: https://imagemagick.org/script/download.php#windows" -ForegroundColor Yellow
    }
    return $false
}

function Ensure-HEIFSupport {
    $heifStoreId = "9PMMSR1CGPWG"

    if ($DryRun) {
        Write-Host "[DryRun] Would ensure HEIF Image Extensions via winget (Store ID: $heifStoreId)." -ForegroundColor Yellow
        return
    }

    if ($AutoInstall -and (Ensure-Winget)) {
        Write-Host "Ensuring HEIF Image Extensions via winget..." -ForegroundColor Cyan
        try {
            winget install --id $heifStoreId -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
        } catch {
            Write-Warning "winget install for HEIF Image Extensions may have failed: $($_.Exception.Message)"
        }
    }

    Write-Host "If HEIF decoding still fails, install from Microsoft Store (free)." -ForegroundColor Yellow
    Write-Host "Opening Store page for HEIF Image Extensions..." -ForegroundColor Yellow
    Start-Process "ms-windows-store://pdp/?ProductId=$heifStoreId"
}

if (-not (Test-Path -Path $Folder -PathType Container)) {
    Write-Error "Folder not found: $Folder"
    exit 1
}

$imOk = $true
if (-not $DryRun) {
    $imOk = Ensure-ImageMagick
    Ensure-HEIFSupport
} else {
    Write-Host "[DryRun] Skipping dependency checks and installation." -ForegroundColor Yellow
}

if (-not $imOk -and -not $DryRun) {
    Write-Error "ImageMagick is required. Aborting."
    exit 1
}

Write-Host "Scanning for .heic files..." -ForegroundColor Green
Write-Host "Source folder: $Folder" -ForegroundColor Green
if ($Recurse) { Write-Host "Mode: recursive" -ForegroundColor Green }
Write-Host "Output format: .$OutputExt" -ForegroundColor Green
Write-Host "JPEG quality: $Quality" -ForegroundColor Green
if ($DryRun) { Write-Host "Mode: DryRun (no changes will be made)" -ForegroundColor Green }
Write-Host ""

$items = Get-ChildItem -Path $Folder -File -Filter *.heic -Recurse:$Recurse -ErrorAction SilentlyContinue

if (-not $items -or $items.Count -eq 0) {
    Write-Warning "No .heic files found."
    exit 0
}

$success = 0
$failed  = 0

foreach ($f in $items) {
    $heic = $f.FullName
    $base = [System.IO.Path]::Combine($f.DirectoryName, [System.IO.Path]::GetFileNameWithoutExtension($f.Name))
    $out  = "$base.$OutputExt"
    $mp4  = "$base.mp4"

    if ($DryRun) {
        Write-Host "[DryRun] Would convert: $heic -> $out (quality $Quality)" -ForegroundColor Cyan
        if (Test-Path -Path $mp4) {
            Write-Host "[DryRun] Would delete paired MP4: $mp4" -ForegroundColor DarkYellow
        }
        Write-Host "[DryRun] Would delete original HEIC: $heic" -ForegroundColor DarkYellow
        continue
    }

    try {
        & magick "$heic" -quality $Quality "$out"

        if (Test-Path -Path $out) {
            Write-Host "Converted: $heic -> $out (quality $Quality)" -ForegroundColor Cyan

            if (Test-Path -Path $mp4) {
                Remove-Item -Path $mp4 -Force
                Write-Host "Deleted paired MP4: $mp4" -ForegroundColor DarkYellow
            }

            Remove-Item -Path $heic -Force
            Write-Host "Deleted original HEIC: $heic" -ForegroundColor DarkYellow

            $success++
        } else {
            Write-Warning "Output not created for: $heic"
            $failed++
        }
    } catch {
        Write-Warning "Failed: $heic`nReason: $($_.Exception.Message)"
        $failed++
    }
}

if (-not $DryRun) {
    Write-Host ""
    Write-Host "Done. Converted: $success; Failed: $failed" -ForegroundColor Green
} else {
    Write-Host ""
    Write-Host "DryRun complete. No changes were made." -ForegroundColor Green
}
