<#
.SYNOPSIS
    Convert HEIC photos to JPG/JPEG while preserving useful metadata,
    filesystem timestamps, and the visually correct orientation.

.DESCRIPTION
    Requires ImageMagick 7 and ExifTool. Both are mandatory. Missing tools
    are automatically installed using winget (unless -AutoInstall:$false).
    The script stops rather than silently losing photo metadata.

    - Keeps original HEIC files by default.
    - Never deletes paired MOV/MP4 Live Photo videos.
    - Does not overwrite an existing JPG/JPEG.
    - Writes through a temporary JPEG and checks it before publishing.
    - Copies writable EXIF/GPS/IPTC/XMP metadata; normalizes Orientation
      to 1 because image pixels have already been correctly oriented.
    - Preserves HEIC CreationTime and LastWriteTime on the new JPEG.
    - Optionally uses DateTimeOriginal for JPEG filesystem timestamps.
    - Checks dependencies and auto-installs only those that are missing.
      DryRun NEVER installs programs or changes photo files.
    - Optional (off by default) filesystem date fixes for existing photos/videos:
      MOV LastWriteTime from Explorer's Media created date; CreationTime of
      photos/videos from Explorer's Date taken / Media created metadata.
    - DatesOnly skips HEIC conversion and runs just the selected date fixes.

    Note: some HEIC-specific properties (HDR, depth maps, Live Photo links,
    and certain Apple-specific metadata) cannot be stored in plain JPEG.

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -DryRun

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -Quality 95

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -UseCaptureDateForFileTime

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -DeleteOriginal

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -AutoInstall:$false

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -DryRun -FixMovModifiedDate -FixMediaCreationDate

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -FixMovModifiedDate -FixMediaCreationDate

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -DatesOnly -DryRun

.EXAMPLE
    .\Convert-Heic-Metadatos.ps1 -Folder 'D:\Fotos' -Recurse -DatesOnly -NoConfirm

.PARAMETER AutoInstall
    Automatically install ImageMagick.Q16-HDRI and OliverBetz.ExifTool with
    winget when missing (default: ON). Use -AutoInstall:$false to disable it.
    Installing implies acceptance of the winget source/package agreements.

.PARAMETER FixMovModifiedDate
    For existing MOV files, set LastWriteTime from Explorer's Media created
    metadata (System.Media.DateEncoded). Does not affect MP4 LastWriteTime.

.PARAMETER FixMediaCreationDate
    For photos, set CreationTime from Explorer's Date taken metadata
    (System.Photo.DateTaken); for videos, use Media created instead.

.PARAMETER DatesOnly
    Do not convert HEIC files; run only date fixes. If neither date-fix
    switch is supplied, both date fixes are enabled automatically.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Folder,

    [switch]$Recurse,

    [ValidateRange(1, 100)]
    [int]$Quality = 95,

    [ValidateSet('jpg', 'jpeg')]
    [string]$OutputExt = 'jpg',

    [switch]$UseCaptureDateForFileTime,

    [switch]$DeleteOriginal,

    [switch]$NoConfirm,

    [switch]$DryRun,

    [switch]$AutoInstall = $true,

    [switch]$FixMovModifiedDate,

    [switch]$FixMediaCreationDate,

    [switch]$DatesOnly
)

function Update-ProcessPath {
    # winget installers may update User/Machine PATH without updating this
    # already-running PowerShell process. Re-read both and keep custom paths.
    $pathParts = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User'),
        $env:Path
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $env:Path = $pathParts -join ';'
}

function Find-Executable {
    param([string]$Name)

    $cmd = Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -ne $cmd) { return $cmd.Source }

    # Some installers put an executable in a known directory, but PATH does
    # not reflect the change yet. Try a small set of standard locations.
    $candidates = @()
    if ($Name -ieq 'magick.exe' -and $env:ProgramFiles) {
        $candidates += @(Get-ChildItem -Path "$env:ProgramFiles\ImageMagick-*\magick.exe" `
            -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
    }
    if ($Name -ieq 'exiftool.exe') {
        if ($env:ProgramFiles) {
            $candidates += (Join-Path $env:ProgramFiles 'ExifTool\exiftool.exe')
        }
        if (${env:ProgramFiles(x86)}) {
            $candidates += (Join-Path ${env:ProgramFiles(x86)} 'ExifTool\exiftool.exe')
        }
        if ($env:LOCALAPPDATA) {
            $candidates += (Join-Path $env:LOCALAPPDATA 'Programs\ExifTool\exiftool.exe')
            $candidates += (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\exiftool.exe')
        }
    }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            return $candidate
        }
    }
    return $null
}

function Install-WithWinget {
    param([string]$PackageId)
    $winget = Find-Executable 'winget.exe'
    if (-not $winget) {
        Write-Warning "winget.exe is unavailable; cannot install $PackageId automatically."
        return
    }

    Write-Host "Installing $PackageId using winget..." -ForegroundColor Yellow
    & $winget install --id $PackageId --exact --source winget --silent `
        --accept-source-agreements --accept-package-agreements 2>&1 | Out-Host
    $installCode = $LASTEXITCODE
    if ($installCode -ne 0) {
        Write-Warning "winget could not install $PackageId (exit code $installCode)."
    }
}

function Invoke-Checked {
    param(
        [string]$Executable,
        [string[]]$Arguments,
        [string]$Operation
    )

    # Native commands do not reliably throw on nonzero exit codes in Windows PowerShell.
    $lines = @(& $Executable @Arguments 2>&1)
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        $details = ($lines | Out-String).Trim()
        throw "$Operation failed (exit $code). $details"
    }
    return $lines
}

function Get-ExifValue {
    param(
        [string]$Path,
        [string]$Tag,
        [switch]$Numeric
    )

    $args = @('-s3')
    if ($Numeric) { $args += '-n' }
    $args += "-$Tag"
    $args += $Path
    $result = @(Invoke-Checked -Executable $script:ExifToolExe -Arguments $args -Operation "Reading $Tag")
    foreach ($line in $result) {
        $value = ([string]$line).Trim()
        if ($value.Length -gt 0) { return $value }
    }
    return $null
}

# ADDITIVE FEATURE: filesystem date fixes. No conversion code is changed.
# Use the same named Windows Shell properties shown by Explorer in Details.
# Do not infer dates from filenames, filesystem timestamps or other tags.
function Invoke-MediaDateFixes {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$RootPath,

        [switch]$Recursive,

        [switch]$FixMovModified,

        [switch]$FixMediaCreated,

        [switch]$Simulation
    )

    $videoExts = @(
        '.mov', '.mp4', '.m4v', '.avi', '.mkv', '.wmv',
        '.mpg', '.mpeg', '.mts', '.m2ts', '.3gp', '.webm'
    )
    $photoExts = @(
        '.jpg', '.jpeg', '.heic', '.heif', '.png',
        '.tif', '.tiff', '.bmp', '.webp', '.dng',
        '.cr2', '.cr3', '.nef', '.arw', '.orf', '.rw2'
    )

    try {
        $mediaFiles = @(Get-ChildItem -LiteralPath $RootPath -File `
            -Recurse:$Recursive -ErrorAction Stop | Where-Object {
                $ext = $_.Extension.ToLowerInvariant()
                ($FixMediaCreated -and (
                    $videoExts -contains $ext -or $photoExts -contains $ext
                )) -or ($FixMovModified -and $ext -eq '.mov')
            })
    } catch {
        Write-Warning "Unable to enumerate media files: $($_.Exception.Message)"
        return 1
    }

    Write-Host "Date fixes: found $($mediaFiles.Count) eligible file(s)." -ForegroundColor Cyan
    if ($Simulation) {
        Write-Host 'Date fixes: DryRun, no file dates will be changed.' -ForegroundColor Cyan
    }
    if ($mediaFiles.Count -eq 0) { return 0 }

    try {
        $shell = New-Object -ComObject Shell.Application -ErrorAction Stop
    } catch {
        Write-Warning "Windows Shell metadata is unavailable: $($_.Exception.Message)"
        return 1
    }

    $folderCache = @{}
    $changedFiles = 0
    $creationUpdates = 0
    $modifiedUpdates = 0
    $alreadyCorrect = 0
    $missingMetadata = 0
    $errors = 0

    foreach ($file in $mediaFiles) {
        try {
            $ext = $file.Extension.ToLowerInvariant()
            $isVideo = $videoExts -contains $ext
            $updateCreation = [bool]$FixMediaCreated
            $updateModified = [bool]$FixMovModified -and $ext -eq '.mov'

            if ($isVideo) {
                $property = 'System.Media.DateEncoded'
                $dateLabel = 'Media created'
                $kind = 'VIDEO'
            } else {
                $property = 'System.Photo.DateTaken'
                $dateLabel = 'Date taken'
                $kind = 'PHOTO'
            }

            $shellFolder = $folderCache[$file.DirectoryName]
            if ($null -eq $shellFolder) {
                $shellFolder = $shell.Namespace($file.DirectoryName)
                if ($null -eq $shellFolder) {
                    throw 'Windows Shell could not open the containing folder.'
                }
                $folderCache[$file.DirectoryName] = $shellFolder
            }

            $shellItem = $shellFolder.ParseName($file.Name)
            if ($null -eq $shellItem) {
                throw 'Windows Shell could not open the media file.'
            }

            $embeddedDate = $shellItem.ExtendedProperty($property)
            if ($embeddedDate -isnot [datetime]) {
                Write-Host "SKIP (no $dateLabel): $($file.FullName)" -ForegroundColor DarkYellow
                $missingMetadata++
                continue
            }

            # Shell exposes these date properties as UTC-style DateTime values.
            # ToLocalTime() also handles DateTimeKind.Local without a second shift.
            # Verify the displayed result with -DryRun before applying in bulk.
            $newLocalDate = $embeddedDate.ToLocalTime()
            $creationBefore = $file.CreationTime
            $modifiedBefore = $file.LastWriteTime

            # Filesystems have different date resolutions; ignore sub-second noise.
            $changeCreation = $updateCreation -and [Math]::Abs(
                ($creationBefore - $newLocalDate).TotalSeconds
            ) -ge 1
            $changeModified = $updateModified -and [Math]::Abs(
                ($modifiedBefore - $newLocalDate).TotalSeconds
            ) -ge 1

            if (-not $changeCreation -and -not $changeModified) {
                $alreadyCorrect++
                continue
            }

            # Apply only requested filesystem attributes, not embedded metadata.
            if (-not $Simulation) {
                if ($changeCreation) {
                    [System.IO.File]::SetCreationTime($file.FullName, $newLocalDate)
                }
                if ($changeModified) {
                    [System.IO.File]::SetLastWriteTime($file.FullName, $newLocalDate)
                }
            }

            $changedFiles++
            if ($changeCreation) { $creationUpdates++ }
            if ($changeModified) { $modifiedUpdates++ }
            $prefix = if ($Simulation) { '[DryRun]' } else { 'OK' }
            Write-Host "$prefix [$kind] $($file.FullName)" -ForegroundColor Green
            if ($changeCreation) {
                Write-Host ('  CreationTime:  {0} -> {1} ({2})' -f `
                    $creationBefore.ToString('yyyy-MM-dd HH:mm:ss'), `
                    $newLocalDate.ToString('yyyy-MM-dd HH:mm:ss'), $dateLabel)
            }
            if ($changeModified) {
                Write-Host ('  LastWriteTime: {0} -> {1} ({2})' -f `
                    $modifiedBefore.ToString('yyyy-MM-dd HH:mm:ss'), `
                    $newLocalDate.ToString('yyyy-MM-dd HH:mm:ss'), $dateLabel)
            }
        } catch {
            $errors++
            Write-Warning "Date fix failed: $($file.FullName). $($_.Exception.Message)"
        }
    }

    $operation = if ($Simulation) { 'Planned' } else { 'Applied' }
    Write-Host ("Date fixes complete. $operation files: $changedFiles; " +
        "CreationTime changes: $creationUpdates; LastWriteTime changes: $modifiedUpdates; " +
        "already correct: $alreadyCorrect; missing metadata: $missingMetadata; " +
        "errors: $errors.") -ForegroundColor Cyan
    return $errors
}

# All new date changes are strictly opt-in. The original defaults are intact.
if ($DatesOnly -and -not ($FixMovModifiedDate -or $FixMediaCreationDate)) {
    $FixMovModifiedDate = $true
    $FixMediaCreationDate = $true
}
$runDateFixes = $FixMovModifiedDate -or $FixMediaCreationDate

if (-not (Test-Path -LiteralPath $Folder -PathType Container)) {
    Write-Error "Folder does not exist: $Folder"
    exit 1
}

# Enumerate before prompting or checking tools. DryRun needs no installed tools.
try {
    $photos = @(Get-ChildItem -LiteralPath $Folder -File -Filter '*.heic' `
        -Recurse:$Recurse -ErrorAction Stop)
} catch {
    Write-Error "Cannot scan folder: $($_.Exception.Message)"
    exit 1
}

if ($photos.Count -eq 0) {
    Write-Host 'No HEIC files found.' -ForegroundColor Yellow
    if (-not $runDateFixes) { exit 0 }
}

if ($DatesOnly) {
    Write-Host 'DatesOnly: skipping HEIC conversion.' -ForegroundColor Cyan
}

# Preserve the existing HEIC conversion pipeline exactly when it runs.
if (-not $DatesOnly -and $photos.Count -gt 0) {

Write-Host "Found $($photos.Count) HEIC photo(s)." -ForegroundColor Cyan
Write-Host 'Original HEIC files: ' -NoNewline
if ($DeleteOriginal) {
    Write-Host 'DELETE after successful conversion' -ForegroundColor Yellow
} else {
    Write-Host 'KEEP (default)' -ForegroundColor Green
}
Write-Host 'Paired MOV/MP4 Live Photo videos: ALWAYS KEEP' -ForegroundColor Green
if ($runDateFixes) {
    Write-Host 'Selected filesystem date fixes will run after HEIC conversion.' -ForegroundColor Cyan
}

if (-not $DryRun -and -not $NoConfirm) {
    $response = Read-Host 'Continue? (Y/N)'
    if ($response -notin @('Y', 'y', 'S', 's')) {
        Write-Host 'Cancelled.'
        exit 0
    }
}

if (-not $DryRun) {
    Update-ProcessPath
    $script:MagickExe   = Find-Executable 'magick.exe'
    $script:ExifToolExe = Find-Executable 'exiftool.exe'

    if ($AutoInstall -and (-not $script:MagickExe -or -not $script:ExifToolExe)) {
        if (-not $script:MagickExe) {
            Install-WithWinget 'ImageMagick.Q16-HDRI'
        }
        if (-not $script:ExifToolExe) {
            Install-WithWinget 'OliverBetz.ExifTool'
        }
        Update-ProcessPath
        $script:MagickExe   = Find-Executable 'magick.exe'
        $script:ExifToolExe = Find-Executable 'exiftool.exe'
    }

    if (-not $script:MagickExe -or -not $script:ExifToolExe) {
        Write-Warning 'ImageMagick and ExifTool are BOTH required to preserve metadata safely.'
        Write-Host 'Install (once) in PowerShell:' -ForegroundColor Yellow
        Write-Host '  winget install -e --id ImageMagick.Q16-HDRI'
        Write-Host '  winget install -e --id OliverBetz.ExifTool'
        Write-Host 'If they were just installed, reopen PowerShell and run this script again.'
        Write-Host 'To disable automatic installs, pass -AutoInstall:$false.'
        exit 1
    }
    Write-Host 'Dependencies OK: ImageMagick and ExifTool are available.' -ForegroundColor Green
}

$converted = 0
$skipped   = 0
$failed    = 0
$deleted   = 0

foreach ($photo in $photos) {
    $source = $photo.FullName
    $base = [System.IO.Path]::Combine($photo.DirectoryName, $photo.BaseName)
    $target = "$base.$OutputExt"

    # Never replace an existing JPEG, regardless of the selected extension.
    $jpg = "$base.jpg"
    $jpeg = "$base.jpeg"
    if ((Test-Path -LiteralPath $jpg) -or (Test-Path -LiteralPath $jpeg)) {
        Write-Host "SKIP (JPEG already exists): $source" -ForegroundColor DarkYellow
        $skipped++
        continue
    }

    if ($DryRun) {
        Write-Host "[DryRun] Convert: $source -> $target"
        if ($UseCaptureDateForFileTime) {
            Write-Host '[DryRun] Use DateTimeOriginal as CreationTime/LastWriteTime if available.'
        }
        if ($DeleteOriginal) {
            Write-Host "[DryRun] Delete HEIC after validation: $source" -ForegroundColor Yellow
        }
        continue
    }

    # Record file timestamps BEFORE the conversion accesses the source file.
    $createdUtc  = $photo.CreationTimeUtc
    $modifiedUtc = $photo.LastWriteTimeUtc
    $accessedUtc = $photo.LastAccessTimeUtc

    # A .jpg temporary name is deliberate: both programs infer the format from it.
    $tempName = '.' + $photo.BaseName + '.' + [guid]::NewGuid().ToString('N') + '.working.jpg'
    $temp = [System.IO.Path]::Combine($photo.DirectoryName, $tempName)
    $published = $false

    try {
        $originalTaken = Get-ExifValue -Path $source -Tag 'DateTimeOriginal'
        $verifyTags = @('DateTimeOriginal', 'GPSLatitude', 'GPSLongitude', 'Make', 'Model')
        $before = @{}
        foreach ($tag in $verifyTags) {
            $before[$tag] = Get-ExifValue -Path $source -Tag $tag
        }

        # libheif/ImageMagick normally apply HEIC container orientation while decoding.
        # -auto-orient handles any remaining EXIF orientation. Never reapply the old
        # orientation tag after this step; otherwise Windows may rotate the JPG twice.
        $convertArgs = @(
            '-define', 'heic:primary-image=true',
            $source,
            '-auto-orient',
            '-quality', [string]$Quality,
            $temp
        )
        $null = Invoke-Checked -Executable $script:MagickExe `
            -Arguments $convertArgs -Operation 'HEIC to JPEG conversion'

        if (-not (Test-Path -LiteralPath $temp -PathType Leaf)) {
            throw 'ImageMagick returned success but produced no JPEG.'
        }
        if ((Get-Item -LiteralPath $temp).Length -eq 0) {
            throw 'JPEG has zero bytes.'
        }

        $probeArgs = @('identify', '-ping', '-format', '%m %w %h', $temp)
        $probe = @(Invoke-Checked -Executable $script:MagickExe `
            -Arguments $probeArgs -Operation 'JPEG verification')
        $probeText = ($probe -join '').Trim()
        $match = [regex]::Match($probeText, '^JPEG\s+(\d+)\s+(\d+)$')
        if (-not $match.Success) {
            throw "Unexpected output format or dimensions: $probeText"
        }
        $width  = [int]$match.Groups[1].Value
        $height = [int]$match.Groups[2].Value
        if ($width -lt 1 -or $height -lt 1) { throw 'Invalid JPEG dimensions.' }

        # Copy all writable metadata that the JPEG format can represent,
        # EXCEPT obsolete orientation and dimensions that describe the HEIC layout.
        # Pixel orientation has already been applied during image decoding.
        # ExifTool explicitly writes Orientation=1 and the new pixel dimensions.
        $metadataArgs = @(
            '-overwrite_original',
            '-TagsFromFile', $source,
            '-All:All',
            '--Orientation',
            '--ExifImageWidth',
            '--ExifImageHeight',
            '-IFD0:Orientation#=1',
            "-ExifImageWidth=$width",
            "-ExifImageHeight=$height",
            $temp
        )
        $null = Invoke-Checked -Executable $script:ExifToolExe `
            -Arguments $metadataArgs -Operation 'Metadata transfer'

        $newOrientation = Get-ExifValue -Path $temp -Tag 'IFD0:Orientation' -Numeric
        if ($newOrientation -ne '1') {
            throw "Unexpected JPEG Orientation: $newOrientation (expected 1)."
        }

        # Ensure key photo tags were not silently lost. Not every HEIC-only tag
        # has an equivalent JPEG tag, so verification targets common photo tags.
        foreach ($tag in $verifyTags) {
            if (-not [string]::IsNullOrWhiteSpace($before[$tag])) {
                $after = Get-ExifValue -Path $temp -Tag $tag
                if ([string]::IsNullOrWhiteSpace($after)) {
                    throw "Metadata missing in JPEG: $tag"
                }
                if ($tag -eq 'DateTimeOriginal' -and $after -ne $before[$tag]) {
                    throw 'DateTimeOriginal differs from original HEIC.'
                }
            }
        }

        # Optional: use actual capture time as file CreationTime/LastWriteTime.
        # EXIF DateTimeOriginal is generally a local camera timestamp, with no timezone.
        if ($UseCaptureDateForFileTime -and $originalTaken) {
            $capture = [regex]::Match($originalTaken, '^\d{4}:\d{2}:\d{2} \d{2}:\d{2}:\d{2}')
            if ($capture.Success) {
                $takenAt = [datetime]::ParseExact(
                    $capture.Value, 'yyyy:MM:dd HH:mm:ss',
                    [Globalization.CultureInfo]::InvariantCulture,
                    [Globalization.DateTimeStyles]::None
                )
                $createdUtc = $takenAt.ToUniversalTime()
                $modifiedUtc = $takenAt.ToUniversalTime()
            } else {
                Write-Warning "Unrecognized capture date; keeping source filesystem timestamps: $source"
            }
        }

        # Apply dates on the temp file. Renaming within the same directory retains them.
        $temporaryFile = Get-Item -LiteralPath $temp
        $temporaryFile.CreationTimeUtc  = $createdUtc
        $temporaryFile.LastWriteTimeUtc = $modifiedUtc
        $temporaryFile.LastAccessTimeUtc = $accessedUtc

        # System.IO.File.Move never overwrites a destination (unlike some CLI tools).
        [System.IO.File]::Move($temp, $target)
        $published = $true
        $converted++
        Write-Host "OK: $source -> $target" -ForegroundColor Green

        if ($DeleteOriginal) {
            try {
                Remove-Item -LiteralPath $source -Force -ErrorAction Stop
                $deleted++
                Write-Host "  Deleted original HEIC: $source" -ForegroundColor Yellow
            } catch {
                Write-Warning "JPEG is safe, but original HEIC could not be deleted: $source. $($_.Exception.Message)"
            }
        }

    } catch {
        $failed++
        Write-Warning "FAILED: $source`n  $($_.Exception.Message)"
        if ($published) {
            Write-Warning "The output exists at $target; original HEIC was NOT deleted."
        }
    } finally {
        # Only remove an unfinished TEMP file; NEVER remove HEIC/MOV/MP4 here.
        if (Test-Path -LiteralPath $temp -PathType Leaf) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        }
    }
}

if ($DryRun) {
    Write-Host "DryRun complete. Found: $($photos.Count); already present: $skipped. No files changed." -ForegroundColor Cyan
} else {
    Write-Host "Done. Converted: $converted; Skipped: $skipped; Failed: $failed; HEIC deleted: $deleted." -ForegroundColor Cyan
    if ($failed -gt 0 -and -not $runDateFixes) { exit 2 }
}

} # End unchanged HEIC conversion pipeline.

# Run date changes AFTER conversions: newly-created JPEGs are included.
# A metadata-only run never installs ImageMagick or ExifTool.
if ($runDateFixes) {
    # The normal conversion path has already asked for confirmation.
    # Ask only if conversion was skipped, unless -NoConfirm / -DryRun.
    if (($DatesOnly -or $photos.Count -eq 0) -and -not $DryRun -and -not $NoConfirm) {
        $response = Read-Host 'Apply the selected filesystem date fixes? (Y/N)'
        if ($response -notin @('Y', 'y', 'S', 's')) {
            Write-Host 'Cancelled.'
            exit 0
        }
    }

    $dateErrors = Invoke-MediaDateFixes -RootPath $Folder `
        -Recursive:$Recurse -FixMovModified:$FixMovModifiedDate `
        -FixMediaCreated:$FixMediaCreationDate -Simulation:$DryRun

    if (-not $DatesOnly -and $photos.Count -gt 0 -and $failed -gt 0) { exit 2 }
    if ($dateErrors -gt 0) { exit 3 }
}
