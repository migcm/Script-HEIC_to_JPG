# HEIC to JPG Converter for Windows (with Live Photo cleanup)

This PowerShell script converts all **.HEIC** photos to **.JPG** (or **.JPEG**), deletes the paired **.MP4** (the iPhone Live Photo video with the same name), and removes the original **.HEIC** after a successful conversion.

It can also try to install the required software using **winget**.

> ⚠️ **Irreversible deletions**: the script deletes files (`.mp4` and `.heic`) once the `.jpg/.jpeg` is created. Make a backup or test on a copy first.

---

## Requirements

- **Windows 10/11**
- **PowerShell**
- **ImageMagick** (`magick.exe`) – installed automatically with `-AutoInstall` (via `winget`) if missing.
- **HEIF Image Extensions** (from Microsoft Store) for decoding `.heic`.
  - The script tries `winget install 9PMMSR1CGPWG` and also opens the Store page if needed.
- **App Installer** (to have `winget` available), if you plan to use `-AutoInstall`.

---

## Installation (optional)

Let the script try to install everything with:

- `ImageMagick`: `winget install --id ImageMagick.ImageMagick -e --silent`
- `HEIF Image Extensions`: `winget install 9PMMSR1CGPWG` (Store package). It also opens the Store page as a fallback.

---

## Usage

1. Save the script as `Convert-Heic.ps1`.
2. Open **PowerShell**.
3. Run (adjust the folder path as needed):

```powershell
powershell -ExecutionPolicy Bypass -File .\Convert-Heic.ps1 -Folder "D:\Photos" -Recurse -OutputExt jpg -AutoInstall -Quality 85
```

### Parameters

- `-Folder` (**required**): the folder containing your photos.
- `-Recurse` (optional): also process subfolders.
- `-OutputExt` (optional): `jpg` (default) or `jpeg`.
- `-AutoInstall` (optional): tries to install ImageMagick and HEIF support via `winget`.
- `-DryRun` (optional): **simulation mode** – prints what would happen without converting or deleting anything and without installing software.
- `-Quality` (optional): JPEG quality (1–100). Default is 92.

### What it does

For each `.heic` file:

1. Converts it to `.jpg`/`.jpeg` using ImageMagick with the given quality.
2. If a `.mp4` with the same base name exists (Live Photo video), it deletes it.
3. Deletes the original `.heic` **after** the new file is created.

---

## Tips

- If conversion fails with a HEIC/HEIF decoding error, open the Microsoft Store and install **HEIF Image Extensions**.
- Lower quality means smaller files, higher quality means larger files.
- Use `-DryRun` first to verify which files will be affected.
- Always test on a small sample before running on your full library.

---

## Help

Run the script **without parameters** to see the embedded help:

```powershell
.\Convert-Heic.ps1
```

---

## License

MIT
