<#
.SYNOPSIS
    Batch converts .HEIC photos to JPG/JPEG on Windows, optionally removes paired .MP4 (iPhone Live Photo),
    and deletes the original .HEIC after a successful conversion.

.DESCRIPTION
    This script scans a target folder (optionally including subfolders) for .heic files and converts each
    to .jpg/.jpeg using ImageMagick (magick.exe). If a .mp4 with the same base name exists (iPhone Live Photo),
    it will be deleted. The original .heic is deleted only after the new image is created correctly.
    The script can attempt to install required software (ImageMagick and HEIF Image Extensions) using winget/Store
    if -AutoInstall is specified.

.PARAMETER Folder
    The folder containing your photos. Use quotes if the path contains spaces.

.PARAMETER Recurse
    Process subfolders recursively.

.PARAMETER Quality
    JPEG quality (1–100). Defaults to 92 which is typically a good balance between quality and size.

.PARAMETER OutputExt
    The desired output extension (jpg or jpeg). Defaults to jpg.

.PARAMETER NoConfirm
    If specified, the script will not prompt for confirmation before processing.

.PARAMETER DryRun
    If specified, the script will only display what actions it would take without actually changing anything.

.PARAMETER AutoInstall
    If specified, the script will try to install ImageMagick via winget and open the HEIF Image Extensions page
    in Microsoft Store if they are not present.

.EXAMPLE
    .\Convert-Heic.ps1 -Folder "C:\Photos" -Recurse

.EXAMPLE
    .\Convert-Heic.ps1 -Folder "C:\Photos" -Quality 85 -OutputExt jpeg -AutoInstall

.NOTES
    Requires ImageMagick (magick.exe) and HEIF Image Extensions on Windows 10/11 for .heic support.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Folder,

    [switch]$Recurse,

    [ValidateRange(1, 100)]
    [int]$Quality = 92,

    [ValidateSet("jpg", "jpeg")]
    [string]$OutputExt = "jpg",

    [switch]$NoConfirm,

    [switch]$DryRun,

    [switch]$AutoInstall
)

function Test-Command {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    return -not [string]::IsNullOrEmpty($cmd)
}

function Ensure-ImageMagick {
    param(
        [switch]$AllowInstall
    )

    if (Test-Command 'magick.exe') {
        return $true
    }

    Write-Warning "ImageMagick (magick.exe) was not found in PATH."

    if ($DryRun) {
        if ($AllowInstall) {
            Write-Host "[DryRun] Would attempt to install ImageMagick via winget." -ForegroundColor Yellow
        } else {
            Write-Host "[DryRun] Would require ImageMagick to be installed manually." -ForegroundColor Yellow
        }
        return $false
    }

    if (-not $AllowInstall) {
        Write-Warning "AutoInstall not enabled. Please install ImageMagick manually:"
        Write-Host "https://imagemagick.org/script/download.php#windows" -ForegroundColor Yellow
        Write-Host "Or re-run with -AutoInstall to let the script try via winget." -ForegroundColor Yellow
        return $false
    }

    if (-not (Test-Command 'winget.exe')) {
        Write-Warning "winget is not available. Please install ImageMagick manually from:"
        Write-Host "https://imagemagick.org/script/download.php#windows" -ForegroundColor Yellow
        return $false
    }

    Write-Host "Attempting to install ImageMagick via winget..." -ForegroundColor Yellow
    try {
        winget install --id=ImageMagick.ImageMagick -e --source=winget -h
    } catch {
        Write-Warning "Failed to install ImageMagick via winget: $($_.Exception.Message)"
    }

    if (Test-Command 'magick.exe') { return $true }

    Write-Warning "ImageMagick (magick.exe) not found after installation attempt."
    Write-Host "Please install it manually: https://imagemagick.org/script/download.php#windows" -ForegroundColor Yellow
    return $false
}

function Ensure-HEIFSupport {
    param(
        [switch]$AllowInstall
    )

    $heifStoreId = "9PMMSR1CGPWG"

    if ($DryRun) {
        if ($AllowInstall) {
            Write-Host "[DryRun] Would check/install HEIF Image Extensions from Microsoft Store." -ForegroundColor Yellow
        } else {
            Write-Host "[DryRun] Would require HEIF Image Extensions to be already installed." -ForegroundColor Yellow
        }
        return
    }

    Write-Host "Checking if HEIF Image Extensions are installed..." -ForegroundColor Yellow
    try {
        $app = Get-AppxPackage -Name "*HEIFImageExtension*" -ErrorAction SilentlyContinue
        if ($null -ne $app) {
            Write-Host "HEIF Image Extensions are already installed." -ForegroundColor Green
            return
        }

        if (-not $AllowInstall) {
            Write-Warning "HEIF Image Extensions not found."
            Write-Host "Please install 'HEIF Image Extensions' from Microsoft Store manually," `
                "or re-run the script with -AutoInstall." -ForegroundColor Yellow
            return
        }

        Write-Host "HEIF Image Extensions not found. Attempting to open Microsoft Store..." -ForegroundColor Yellow
        Start-Process "ms-windows-store://pdp/?productid=$heifStoreId"
        Write-Host "Please install 'HEIF Image Extensions' from the Microsoft Store window that opened." -ForegroundColor Yellow
    } catch {
        Write-Warning "Could not verify or install HEIF Image Extensions: $($_.Exception.Message)"
    }
}

# Validate folder
if (-not (Test-Path -Path $Folder -PathType Container)) {
    Write-Error "The specified folder does not exist or is not a directory: $Folder"
    exit 1
}

# Confirm
if (-not $NoConfirm -and -not $DryRun) {
    Write-Host "This will convert all .heic files in '$Folder' (Recurse: $Recurse) to .$OutputExt using quality $Quality." -ForegroundColor Yellow
    Write-Host "Any paired .mp4 (same base name) will be deleted, and original .heic files will be removed after successful conversion." -ForegroundColor Yellow
    $confirmation = Read-Host "Do you want to proceed? (Y/N)"
    if ($confirmation -notin @("Y", "y")) {
        Write-Host "Operation cancelled by user."
        exit 0
    }
}

# Check dependencies
if (-not (Ensure-ImageMagick -AllowInstall:$AutoInstall)) {
    Write-Error "ImageMagick is required. Exiting."
    exit 1
}

Ensure-HEIFSupport -AllowInstall:$AutoInstall

# Get .heic files
Write-Host "Scanning for .heic files in '$Folder'..." -ForegroundColor Cyan

if ($Recurse) {
    $items = Get-ChildItem -Path $Folder -Filter *.heic -File -Recurse
} else {
    $items = Get-ChildItem -Path $Folder -Filter *.heic -File
}

if (-not $items -or $items.Count -eq 0) {
    Write-Host "No .heic files found in the specified folder." -ForegroundColor Yellow
    exit 0
}

Write-Host "Found $($items.Count) .heic file(s)." -ForegroundColor Green

$success = 0
$failed  = 0

# Detect ExifTool (optional)
$ExifToolCommand = $null
if (Test-Command 'exiftool.exe') {
    $ExifToolCommand = 'exiftool.exe'
} elseif (Test-Command 'exiftool') {
    $ExifToolCommand = 'exiftool'
}

if ($ExifToolCommand) {
    Write-Host "ExifTool detected: $ExifToolCommand (EXIF metadata will be copied)." -ForegroundColor Green
} else {
    Write-Host "ExifTool not found. EXIF metadata will be preserved only as handled by ImageMagick." -ForegroundColor Yellow
}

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

            # If ExifTool is available, copy all EXIF metadata (including capture date) from HEIC to JPG
            if ($ExifToolCommand) {
                try {
                    & $ExifToolCommand -tagsFromFile "$heic" -All:All -overwrite_original "$out" | Out-Null
                } catch {
                    Write-Warning "ExifTool failed for: $out`nReason: $($_.Exception.Message)"
                }
            }

            # Sync filesystem timestamps from HEIC to JPG so file dates match the original
            try {
                $src = Get-Item $heic
                $dst = Get-Item $out
                $dst.CreationTime  = $src.CreationTime
                $dst.LastWriteTime = $src.LastWriteTime
            } catch {
                Write-Warning "Could not copy timestamps from HEIC to JPG for: $heic`nReason: $($_.Exception.Message)"
            }

            Write-Host "Converted: $heic -> $out (quality $Quality)" -ForegroundColor Cyan

            if (Test-Path -Path $mp4) {
                try {
                    Remove-Item -Path $mp4 -Force
                    Write-Host "Deleted paired MP4: $mp4" -ForegroundColor DarkYellow
                } catch {
                    Write-Warning "Could not delete paired MP4: $mp4`nReason: $($_.Exception.Message)"
                }
            }

            try {
                Remove-Item -Path $heic -Force
                Write-Host "Deleted original HEIC: $heic" -ForegroundColor DarkYellow
            } catch {
                Write-Warning "Could not delete original HEIC: $heic`nReason: $($_.Exception.Message)"
            }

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
