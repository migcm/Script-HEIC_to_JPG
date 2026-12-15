# Convert-Heic-Metadatos-Fechas

Conversor de fotografías **HEIC a JPG/JPEG en Windows (PowerShell)** que intenta conservar los metadatos fotográficos, respeta la orientación de las imágenes y permite **usar la fecha real de captura como fecha de creación y modificación del JPG**.

Además, incorpora dos funciones **opcionales e independientes** para corregir las fechas de archivos multimedia que ya existen en tus carpetas:

- **Vídeos MOV:** establecer la **fecha de última modificación** a partir de **«Medio creado»**.
- **Fotos y vídeos:** establecer la **fecha de creación del archivo** a partir de **«Fecha de captura»** (fotos) o **«Medio creado»** (vídeos).

> **Importante:** la conversión HEIC → JPEG mantiene su funcionamiento original. Las nuevas correcciones de fechas **no se activan por defecto**; solo se ejecutan si indicas sus parámetros. Para convertir HEIC y ordenar los JPEG por su fecha de captura, sigue siendo recomendable `-UseCaptureDateForFileTime`.

## 1. Uso rápido (recomendado)

### Paso 1. Coloca los archivos en una carpeta

Necesitas:

- `Convert-Heic-Metadatos-Fechas.ps1`: el conversor con las nuevas opciones de fechas.
- `README.md`: estas instrucciones.

Si los has recibido dentro de un ZIP, descomprímelo primero. **Los comandos de este README utilizan el nombre `Convert-Heic-Metadatos-Fechas.ps1`**. Si lo renombras, adapta el nombre en los ejemplos.

### Paso 2. Abre PowerShell en la carpeta del script

Desde el Explorador de archivos, entra en la carpeta donde está el `.ps1`, escribe `powershell` en la barra de direcciones y pulsa **Intro**. También puedes usar `cd` para cambiar de carpeta desde una ventana de PowerShell.

### Paso 3. Desbloquea el script (si lo has descargado)

Windows puede bloquear los scripts `.ps1` descargados de Internet porque no están firmados digitalmente. Si confías en el archivo, ejecuta:

```powershell
Unblock-File -Path ".\Convert-Heic-Metadatos-Fechas.ps1"
```

Esto elimina la marca de archivo descargado de Internet **solo para ese fichero**. No requiere cambiar la política de ejecución de PowerShell ni ejecutar la consola como administrador.

### Paso 4. Simula la conversión y las correcciones de fechas

Sustituye la ruta por la de tus fotografías:

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime -FixMovModifiedDate -FixMediaCreationDate -DryRun
```

La simulación **no convierte, no instala programas, no modifica fechas ni borra archivos**. Enumera los HEIC que se convertirían, identifica los JPG/JPEG existentes y muestra las correcciones de fecha previstas para los archivos multimedia **que ya existen**.

Ten en cuenta que, al no crear ningún JPEG, **no puede simular las fechas finales de los nuevos JPEG que todavía no existen**. Sí consulta los metadatos multimedia de los archivos existentes para calcular las fechas previstas.

### Paso 5. Ejecuta la conversión y las correcciones de fechas

**Comando recomendado si quieres hacer las tres cosas en una sola ejecución:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime -FixMovModifiedDate -FixMediaCreationDate
```

- `-Folder`: carpeta que se va a procesar.
- `-Recurse`: incluye las subcarpetas (puedes quitarlo para actuar solo sobre la carpeta indicada).
- **`-UseCaptureDateForFileTime`**: durante la conversión, si el HEIC tiene `DateTimeOriginal` válido, usa esa fecha para la **creación y modificación del JPEG generado**.
- **`-FixMovModifiedDate`**: corrige la **última modificación de los MOV** a partir de «Medio creado».
- **`-FixMediaCreationDate`**: corrige la **fecha de creación de las fotos y vídeos** a partir de «Fecha de captura» o «Medio creado», respectivamente.

El script solicita confirmación antes de empezar, salvo que indiques `-NoConfirm`. Los JPEG se generan **en la misma carpeta que los HEIC**, con el mismo nombre base; no reorganiza ni mueve los archivos originales. **Las correcciones de fechas se ejecutan después de la conversión**, por lo que pueden afectar también a los JPEG recién creados.

**Si solo quieres convertir HEIC, exactamente como antes**, sin corregir las fechas de otros archivos, utiliza:

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime
```

## 2. Diferencias entre las fechas de Windows y los metadatos

En Windows conviene distinguir entre las fechas guardadas **dentro** de la foto o el vídeo y las fechas del **archivo** en el sistema de archivos:

| Fecha | Qué significa | Qué hace el script |
| --- | --- | --- |
| **Fecha de captura** (EXIF `DateTimeOriginal` / «Fecha de captura») | Momento en el que la cámara tomó la foto. | Se intenta conservar al convertir HEIC a JPEG. También puede utilizarse para las fechas de archivo según los parámetros. |
| **Medio creado** (`System.Media.DateEncoded`) | Fecha multimedia que Windows muestra para el vídeo, cuando está disponible. | Se utiliza para corregir la creación de los vídeos y la última modificación de los MOV. |
| **Fecha de creación** (`CreationTime`) | Fecha de creación del archivo en Windows. | Puede corregirse a partir de la fecha de captura de fotos o la fecha multimedia de vídeos. |
| **Fecha de modificación** (`LastWriteTime`) | Fecha de última modificación del archivo en Windows. | Puede corregirse para MOV; durante la conversión HEIC también puede fijarse en el JPEG generado. |

**Las correcciones modifican fechas del sistema de archivos, no reescriben las etiquetas EXIF ni los metadatos internos de los vídeos.** Si falta la fecha multimedia requerida, el script omite esa corrección; no inventa una fecha a partir del nombre del archivo ni utiliza la fecha de modificación como alternativa.

### Por qué sigue siendo útil `-UseCaptureDateForFileTime`

**Sin ese parámetro**, el conversor copia al JPEG las fechas de creación y modificación **del archivo HEIC en Windows**. Si el HEIC se copió o descargó posteriormente, las fechas del JPEG pueden no coincidir con el momento en que se tomó la fotografía.

**Con ese parámetro**, el conversor toma la fecha EXIF `DateTimeOriginal` del HEIC y la utiliza para las fechas de creación y modificación del JPEG. Si no hay una fecha EXIF utilizable, **mantiene las fechas del archivo HEIC**.

Este parámetro **solo se aplica al JPEG nuevo durante la conversión**. No corrige por sí solo las fechas de JPG existentes, otros formatos de foto ni vídeos. Para ello están las nuevas opciones del apartado siguiente.

**Importante:** la fecha EXIF no siempre incluye información de zona horaria y las fechas multimedia que devuelve Windows pueden interpretarse según la zona horaria del ordenador. **Comprueba las horas mostradas por `-DryRun`** antes de aplicar cambios masivos, especialmente en vídeos grabados durante viajes.

## 3. Corregir fechas de fotos y vídeos sin convertir HEIC

El parámetro **`-DatesOnly`** omite por completo la conversión. Esto sirve, por ejemplo, para corregir una colección que ya tiene JPG generados o vídeos MOV con fechas de archivo incorrectas.

### Corregir ambas fechas (simulación)

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -DatesOnly -DryRun
```

### Corregir ambas fechas (ejecución real)

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -DatesOnly
```

**Al usar `-DatesOnly` sin indicar ninguna de las dos opciones de corrección, el script activa automáticamente ambas:** `-FixMovModifiedDate` y `-FixMediaCreationDate`.

### Corregir únicamente la última modificación de los MOV

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -DatesOnly -FixMovModifiedDate
```

Solo modifica `LastWriteTime` de archivos `.MOV` cuando existe «Medio creado». **No modifica la fecha de creación** ni afecta a los MP4 en esta operación.

### Corregir únicamente la fecha de creación de fotos y vídeos

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -DatesOnly -FixMediaCreationDate
```

Solo modifica `CreationTime` de los archivos multimedia compatibles, tomando **«Fecha de captura»** en las fotos y **«Medio creado»** en los vídeos. **No modifica `LastWriteTime`** de estos archivos.

### Qué extensiones se procesan

| Función | Extensiones |
| --- | --- |
| `-FixMovModifiedDate` | `.mov` |
| `-FixMediaCreationDate` — fotos | `.jpg`, `.jpeg`, `.heic`, `.heif`, `.png`, `.tif`, `.tiff`, `.bmp`, `.webp`, `.dng`, `.cr2`, `.cr3`, `.nef`, `.arw`, `.orf`, `.rw2` |
| `-FixMediaCreationDate` — vídeos | `.mov`, `.mp4`, `.m4v`, `.avi`, `.mkv`, `.wmv`, `.mpg`, `.mpeg`, `.mts`, `.m2ts`, `.3gp`, `.webm` |

La extensión figure en la lista **no garantiza que Windows pueda leer su fecha multimedia**. En formatos HEIC, RAW o determinados contenedores de vídeo puede necesitarse soporte adicional en Windows. Si el Explorador no proporciona el metadato requerido, el script omite el archivo y lo indica.

El procesamiento de fechas utiliza **Windows Shell**, sin necesidad de ImageMagick ni ExifTool. En modo `-DatesOnly` **no se comprueban ni instalan** esas herramientas. Al igual que en la conversión, `-Recurse` es opcional y `-DryRun` permite revisar antes de aplicar cambios.

## 4. Qué conserva la conversión HEIC → JPEG y cuáles son sus límites

- Intenta conservar **fecha de captura, GPS, cámara y otros metadatos EXIF/IPTC/XMP** compatibles con JPEG.
- Corrige la orientación de la imagen durante la conversión y establece `Orientation = 1` en el JPEG para evitar giros adicionales.
- Mantiene la resolución de salida, sin una operación de redimensionado intencionada.
- Utiliza **calidad JPEG 95** por defecto (configurable).
- **Conserva los HEIC originales** por defecto.
- **No elimina los vídeos MOV/MP4** asociados a Live Photos.
- No sobrescribe JPG o JPEG existentes con el mismo nombre base.
- Comprueba que se haya generado un JPEG válido y verifica algunos metadatos importantes; informa de los archivos fallidos.

> **HEIC y JPEG no son idénticos.** La conversión a JPEG implica recompresión y puede perder funciones específicas de HEIC (HDR, mapas de profundidad o ciertos metadatos de Apple). Por eso se recomienda conservar los originales, al menos hasta verificar el resultado.

### ¿Y si ya convertí fotos anteriormente?

El script **no sobrescribe** JPG o JPEG existentes. Si ya hay un JPEG con el mismo nombre base que el HEIC, la conversión se omite. Sin embargo, ahora puedes **corregir la fecha de creación de ese JPEG existente** con `-DatesOnly -FixMediaCreationDate` sin regenerarlo.

Recuerda que esa corrección **no cambia su fecha de modificación**. Si necesitas rehacer una conversión, conserva una copia de seguridad antes de retirar cualquier JPEG existente. Las nuevas funciones de fechas no implican borrar originales.

## 5. Instalación automática de ImageMagick y ExifTool

Para **convertir HEIC a JPEG**, el script necesita **ImageMagick 7** y **ExifTool**. Ambos son obligatorios en ese modo para mantener el procedimiento original de conversión y verificación de metadatos.

**No necesitas instalarlos manualmente:** durante una conversión real, el script intenta localizar las herramientas y, si falta alguna, instalarla mediante `winget`:

```powershell
winget install -e --id ImageMagick.Q16-HDRI
winget install -e --id OliverBetz.ExifTool
```

Estos comandos se incluyen como referencia; no hace falta ejecutarlos antes de lanzar el script. La instalación automática puede requerir permisos o mostrar avisos de Windows. Si acabas de instalar una herramienta y sigue sin detectarse, cierra y abre PowerShell e inténtalo de nuevo.

Si no quieres que instale herramientas automáticamente, añade `-AutoInstall:$false`. Si faltan dependencias necesarias para la conversión, se detendrá.

**Excepción:** si utilizas `-DatesOnly`, no se convierte ninguna imagen y **no hacen falta ImageMagick ni ExifTool**. El modo `-DryRun` tampoco instala programas.

## 6. Opciones adicionales

**Procesar solo la carpeta indicada, sin subcarpetas:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -UseCaptureDateForFileTime
```

**Elegir una calidad JPEG diferente:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime -Quality 90
```

**Generar `.jpeg` en lugar de `.jpg`:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime -OutputExt jpeg
```

**No preguntar antes de aplicar cambios:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -DatesOnly -NoConfirm
```

**Eliminar los HEIC después de convertirlos y validarlos:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime -DeleteOriginal
```

**Precaución:** `-DeleteOriginal` elimina los HEIC convertidos correctamente. No lo utilices hasta verificar una selección de fotos horizontales, verticales y con GPS y hasta disponer de una copia de seguridad. Los vídeos MOV/MP4 no se eliminan.

### Referencia de parámetros

| Parámetro | Valor por defecto | Utilidad |
| --- | --- | --- |
| `-Folder` | Obligatorio | Ruta a la carpeta de fotos y vídeos. |
| `-Recurse` | No | Procesar también subcarpetas. |
| `-UseCaptureDateForFileTime` | No | En la conversión HEIC, establecer `CreationTime` y `LastWriteTime` del JPEG desde `DateTimeOriginal`, si existe. |
| `-FixMovModifiedDate` | No | Corregir `LastWriteTime` de archivos MOV desde «Medio creado». |
| `-FixMediaCreationDate` | No | Corregir `CreationTime` de fotos y vídeos desde sus metadatos de captura/creación multimedia. |
| `-DatesOnly` | No | No convertir HEIC; ejecutar solo las correcciones de fechas. Sin otros parámetros de fechas, activa ambas correcciones. |
| `-Quality` | `95` | Calidad JPEG de 1 a 100; solo para conversión. |
| `-OutputExt` | `jpg` | Elegir `jpg` o `jpeg` al convertir. |
| `-DryRun` | No | Simular sin instalar, convertir, modificar fechas ni borrar archivos. |
| `-AutoInstall` | Sí | Instalar dependencias faltantes durante una conversión. Desactivar con `-AutoInstall:$false`. |
| `-NoConfirm` | No | Omitir la pregunta de confirmación en ejecuciones reales. |
| `-DeleteOriginal` | No | Borrar HEIC convertidos y validados; no afecta a vídeos. |

## 7. Solución de problemas

### «El archivo no está firmado digitalmente / no se puede ejecutar el script»

Comprueba que confías en el script y, desde su carpeta, ejecuta:

```powershell
Unblock-File -Path ".\Convert-Heic-Metadatos-Fechas.ps1"
```

Vuelve a lanzar el comando correspondiente del apartado 1 o 3.

Si sigue bloqueado, puedes consultar las políticas activas:

```powershell
Get-ExecutionPolicy -List
```

Si las políticas de tu equipo lo permiten, existe la alternativa de autorizar scripts **solo en la sesión actual**:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
```

Ese cambio termina al cerrar PowerShell, aunque reduce las comprobaciones de ejecución durante la sesión. **No lo utilices para eludir las restricciones de seguridad de un equipo administrado por tu organización**; en ese caso, consúltalo con el administrador.

### «El JPEG se ha creado, pero su fecha no es la esperada»

1. Comprueba que ejecutaste la conversión con `-UseCaptureDateForFileTime`.
2. Comprueba que el HEIC incluye `DateTimeOriginal`.
3. Recuerda que los JPG/JPEG existentes **no se vuelven a convertir**.
4. Si añadiste `-FixMediaCreationDate`, recuerda que esa corrección se ejecuta **después** y puede actualizar de nuevo `CreationTime` del JPEG a partir de la fecha leída por Windows.
5. Comprueba posibles diferencias de zona horaria.

Para consultar la fecha de captura de una foto con ExifTool:

```powershell
exiftool -DateTimeOriginal "C:\Ruta\De\Tus\Fotos\IMG_0001.HEIC"
```

### «Un vídeo sigue mostrando la fecha de modificación incorrecta»

- Comprueba que usaste `-FixMovModifiedDate` (o `-DatesOnly` sin opciones adicionales).
- Esa función actúa **únicamente sobre MOV**, no sobre MP4 u otros vídeos.
- Abre **Propiedades > Detalles** del MOV y comprueba que existe «Medio creado».
- Ejecuta el comando con `-DryRun` para verificar qué fecha se aplicaría. Si la hora cambia varias horas, revisa las zonas horarias antes de modificar archivos.

### «La fecha de creación de una foto o vídeo no cambia»

- Comprueba que usaste `-FixMediaCreationDate` (o `-DatesOnly` sin opciones adicionales).
- Comprueba que Windows muestra «Fecha de captura» en la foto o «Medio creado» en el vídeo.
- El script omite archivos sin metadatos válidos y deja sin cambios los que ya tienen la fecha correcta.
- Si Windows no puede interpretar un HEIC, RAW o vídeo concreto, puede que no exponga su fecha multimedia aunque el archivo la contenga internamente.

### «No convierte una foto»

Si ya existe `IMG_0001.jpg` o `IMG_0001.jpeg`, el script omite ese HEIC para evitar sobrescribir archivos. Si informa de un error de conversión o metadatos, conserva el original. Asegúrate también de no estar usando `-DatesOnly`, que desactiva toda conversión.

### «ImageMagick no consigue abrir HEIC»

Comprueba que la instalación de ImageMagick tiene soporte para HEIC:

```powershell
magick -list format | Select-String HEIC
```

---

**Comando recomendado: convertir HEIC y corregir fechas de fotos y vídeos:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -UseCaptureDateForFileTime -FixMovModifiedDate -FixMediaCreationDate
```

**Comando recomendado si ya tienes las fotos convertidas y solo quieres corregir fechas:**

```powershell
.\Convert-Heic-Metadatos-Fechas.ps1 -Folder "C:\Ruta\De\Tus\Fotos" -Recurse -DatesOnly
```
