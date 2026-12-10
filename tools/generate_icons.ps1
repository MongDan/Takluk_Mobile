# Script pembuat ikon launcher Android dari assets/images/logotakluk.jpeg
Add-Type -AssemblyName System.Drawing

$root = 'C:\Users\User\Takluk_Mobile'
$srcPath = "$root\assets\images\logotakluk.jpeg"
$res = "$root\android\app\src\main\res"

$src = [System.Drawing.Image]::FromFile($srcPath)

function Save-Icon([System.Drawing.Image]$source, [int]$size, [string]$path) {
  $bmp = New-Object System.Drawing.Bitmap($size, $size)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $g.Clear([System.Drawing.Color]::White)
  $g.DrawImage($source, 0, 0, $size, $size)
  $g.Dispose()
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
}

# Ikon bulat (legacy round launcher): logo di dalam lingkaran putih.
function Save-RoundIcon([System.Drawing.Image]$source, [int]$size, [string]$path) {
  $bmp = New-Object System.Drawing.Bitmap($size, $size)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $g.Clear([System.Drawing.Color]::Transparent)

  $circle = New-Object System.Drawing.Drawing2D.GraphicsPath
  $circle.AddEllipse(0, 0, $size - 1, $size - 1)
  $g.SetClip($circle)

  # Latar lingkaran putih
  $white = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
  $g.FillPath($white, $circle)

  # Logo di dalam lingkaran (sedikit margin agar tidak menyentuh tepi)
  $inner = [int]($size * 0.78)
  $pad = [int](($size - $inner) / 2)
  $g.DrawImage($source, $pad, $pad, $inner, $inner)

  $white.Dispose()
  $g.Dispose()
  $circle.Dispose()
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
}

# Ikon "legacy" (pra-Android 8) + round
$legacy = @{
  'mipmap-mdpi'    = 48
  'mipmap-hdpi'    = 72
  'mipmap-xhdpi'   = 96
  'mipmap-xxhdpi'  = 144
  'mipmap-xxxhdpi' = 192
}

foreach ($k in $legacy.Keys) {
  $dir = "$res\$k"
  if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  Save-Icon $src $legacy[$k] "$dir\ic_launcher.png"
  Save-RoundIcon $src $legacy[$k] "$dir\ic_launcher_round.png"
}

# Foreground adaptive icon: logo di-stretch kedalam safe zone ~66%
# dengan latar putih agar menyatu dengan background adaptive icon.
$fg = @{
  'mipmap-mdpi'    = 108
  'mipmap-hdpi'    = 162
  'mipmap-xhdpi'   = 216
  'mipmap-xxhdpi'  = 324
  'mipmap-xxxhdpi' = 432
}

function Save-Foreground([System.Drawing.Image]$source, [int]$size, [string]$path) {
  $bmp = New-Object System.Drawing.Bitmap($size, $size)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $g.Clear([System.Drawing.Color]::White)
  $inner = [int]($size * 0.66)
  $pad = [int](($size - $inner) / 2)
  $g.DrawImage($source, $pad, $pad, $inner, $inner)
  $g.Dispose()
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
}

foreach ($k in $fg.Keys) {
  $dir = "$res\$k"
  Save-Foreground $src $fg[$k] "$dir\ic_launcher_foreground.png"
}

$src.Dispose()
Write-Output 'Icon generated: OK'