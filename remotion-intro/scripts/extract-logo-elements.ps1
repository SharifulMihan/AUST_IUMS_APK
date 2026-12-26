$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectDir = Split-Path -Parent $scriptDir
$srcLogoPath = Join-Path (Split-Path -Parent $projectDir) 'assets\logo\logo-on-green.png'
$outDir = Join-Path $projectDir 'public\logo-elements'
$debugDir = Join-Path $projectDir 'debug'

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
New-Item -ItemType Directory -Force -Path $debugDir | Out-Null

$src = New-Object System.Drawing.Bitmap($srcLogoPath)
$W = $src.Width
$H = $src.Height
Write-Host "Loaded source logo: $srcLogoPath (${W}x${H})"

function New-BlankBitmap([int]$bw, [int]$bh) {
  return New-Object System.Drawing.Bitmap($bw, $bh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
}

function Save-Png([System.Drawing.Bitmap]$bmp, [string]$path) {
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
}

function Copy-Crop([int]$x0, [int]$y0, [int]$x1, [int]$y1, [int]$tuckTopRows, [scriptblock]$filter) {
  $cw = $x1 - $x0 + 1
  $ch = ($y1 - $y0 + 1) + $tuckTopRows
  $dst = New-BlankBitmap $cw $ch
  for ($dx = 0; $dx -lt $cw; $dx++) {
    $sx = $x0 + $dx
    # Top seam tuck: duplicate row y0 upward
    if ($tuckTopRows -gt 0) {
      $topP = $src.GetPixel($sx, $y0)
      $keepTop = if ($null -eq $filter) { $true } else { & $filter $topP }
      if ($keepTop -and $topP.A -gt 0) {
        for ($t = 0; $t -lt $tuckTopRows; $t++) {
          $dst.SetPixel($dx, $t, $topP)
        }
      }
    }
    for ($sy = $y0; $sy -le $y1; $sy++) {
      $p = $src.GetPixel($sx, $sy)
      if ($p.A -eq 0) { continue }
      $keep = if ($null -eq $filter) { $true } else { & $filter $p }
      if ($keep) {
        $dst.SetPixel($dx, ($sy - $y0) + $tuckTopRows, $p)
      }
    }
  }
  return $dst
}

function Add-QuadToPath([System.Drawing.Drawing2D.GraphicsPath]$path, [double]$x0, [double]$y0, [double]$qx, [double]$qy, [double]$x2, [double]$y2) {
  $c1x = $x0 + (2.0 / 3.0) * ($qx - $x0)
  $c1y = $y0 + (2.0 / 3.0) * ($qy - $y0)
  $c2x = $x2 + (2.0 / 3.0) * ($qx - $x2)
  $c2y = $y2 + (2.0 / 3.0) * ($qy - $y2)
  $path.AddBezier([float]$x0, [float]$y0, [float]$c1x, [float]$c1y, [float]$c2x, [float]$c2y, [float]$x2, [float]$y2)
}

function Render-PencilPng([int]$pw, [int]$ph) {
  $bmp = New-BlankBitmap $pw $ph
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $g.Clear([System.Drawing.Color]::Transparent)

  # Map viewBox (44, -51.5, 17.5, 66.7) -> (0, 0, pw, ph)
  $sx = $pw / 17.5
  $sy = $ph / 66.7
  $mx = { param([double]$vx) [double](($vx - 44.0) * $sx) }
  $my = { param([double]$vy) [double](($vy + 51.5) * $sy) }

  # 1. Yellow full body: M44 -45 Q44 -51.5 50.5 -51.5 H55.0 Q61.5 -51.5 61.5 -45 V-9 H44 Z
  $body = New-Object System.Drawing.Drawing2D.GraphicsPath
  Add-QuadToPath $body (& $mx 44) (& $my -45) (& $mx 44) (& $my -51.5) (& $mx 50.5) (& $my -51.5)
  $body.AddLine([float](& $mx 50.5), [float](& $my -51.5), [float](& $mx 55.0), [float](& $my -51.5))
  Add-QuadToPath $body (& $mx 55.0) (& $my -51.5) (& $mx 61.5) (& $my -51.5) (& $mx 61.5) (& $my -45)
  $body.AddLine([float](& $mx 61.5), [float](& $my -45), [float](& $mx 61.5), [float](& $my -9))
  $body.AddLine([float](& $mx 61.5), [float](& $my -9), [float](& $mx 44), [float](& $my -9))
  $body.CloseFigure()
  $bYellow = New-Object System.Drawing.SolidBrush([System.Drawing.ColorTranslator]::FromHtml('#FFE645'))
  $g.FillPath($bYellow, $body)

  # 2. Right shade clipped to body: x >= 55.2
  $shade = New-Object System.Drawing.Drawing2D.GraphicsPath
  $shade.AddLine([float](& $mx 55.2), [float](& $my -51.5), [float](& $mx 55.0), [float](& $my -51.5))
  Add-QuadToPath $shade (& $mx 55.0) (& $my -51.5) (& $mx 61.5) (& $my -51.5) (& $mx 61.5) (& $my -45)
  $shade.AddLine([float](& $mx 61.5), [float](& $my -45), [float](& $mx 61.5), [float](& $my -9))
  $shade.AddLine([float](& $mx 61.5), [float](& $my -9), [float](& $mx 55.2), [float](& $my -9))
  $shade.CloseFigure()
  $bShade = New-Object System.Drawing.SolidBrush([System.Drawing.ColorTranslator]::FromHtml('#F2C61B'))
  $g.FillPath($bShade, $shade)

  # 3. White ferrule band: x=44, y=-41.5, w=17.5, h=4.6
  $bWhite = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
  $g.FillRectangle($bWhite, [float](& $mx 44), [float](& $my -41.5), [float](17.5 * $sx), [float](4.6 * $sy))

  # 4. White scalloped wood cone
  $cone = New-Object System.Drawing.Drawing2D.GraphicsPath
  Add-QuadToPath $cone (& $mx 44) (& $my -9.5) (& $mx 46.9) (& $my -13) (& $mx 49.8) (& $my -9.5)
  Add-QuadToPath $cone (& $mx 49.8) (& $my -9.5) (& $mx 52.75) (& $my -13) (& $mx 55.7) (& $my -9.5)
  Add-QuadToPath $cone (& $mx 55.7) (& $my -9.5) (& $mx 58.6) (& $my -13) (& $mx 61.5) (& $my -9.5)
  $cone.AddLine([float](& $mx 61.5), [float](& $my -9.5), [float](& $mx 52.75), [float](& $my 15.2))
  $cone.CloseFigure()
  $g.FillPath($bWhite, $cone)

  # 5. Dark graphite tip: M49.7 6.6 H55.8 L52.75 15.2 Z
  $tip = New-Object System.Drawing.Drawing2D.GraphicsPath
  $tip.AddLine([float](& $mx 49.7), [float](& $my 6.6), [float](& $mx 55.8), [float](& $my 6.6))
  $tip.AddLine([float](& $mx 55.8), [float](& $my 6.6), [float](& $mx 52.75), [float](& $my 15.2))
  $tip.CloseFigure()
  $bTip = New-Object System.Drawing.SolidBrush([System.Drawing.ColorTranslator]::FromHtml('#10201A'))
  $g.FillPath($bTip, $tip)

  $bYellow.Dispose(); $bShade.Dispose(); $bWhite.Dispose(); $bTip.Dispose()
  $body.Dispose(); $shade.Dispose(); $cone.Dispose(); $tip.Dispose()
  $g.Dispose()
  return $bmp
}

$manifestElements = @()

# 1. matra.png (rows 0..70 — row 70 is the last full matra bar row)
$matra = Copy-Crop 0 0 1024 70 0 $null
Save-Png $matra (Join-Path $outDir 'matra.png')
$manifestElements += [ordered]@{ id = 'matra'; file = 'matra.png'; x = 0; y = 0; width = $matra.Width; height = $matra.Height; label = 'Matra (bar)' }

# 2. char_a1.png (source rows 71..319 + 3px upward seam tuck from clean row 71)
$a1 = Copy-Crop 21 71 257 319 3 $null
Save-Png $a1 (Join-Path $outDir 'char_a1.png')
$manifestElements += [ordered]@{ id = 'char_a1'; file = 'char_a1.png'; x = 21; y = 68; width = $a1.Width; height = $a1.Height; label = 'a (amর)' }

# 3. char_m.png (source rows 71..313 + 3px upward seam tuck from clean row 71)
$m = Copy-Crop 300 71 686 313 3 $null
Save-Png $m (Join-Path $outDir 'char_m.png')
$manifestElements += [ordered]@{ id = 'char_m'; file = 'char_m.png'; x = 300; y = 68; width = $m.Width; height = $m.Height; label = 'm (amর)' }

# 4. char_ro.png (source rows 71..315 + 3px upward seam tuck, exclude yellow/warm nukta pixels)
$roFilter = {
  param($p)
  ($p.B -ge 200) -and ([Math]::Abs([int]$p.R - [int]$p.B) -lt 25)
}
$ro = Copy-Crop 718 71 973 315 3 $roFilter
Save-Png $ro (Join-Path $outDir 'char_ro.png')
$manifestElements += [ordered]@{ id = 'char_ro'; file = 'char_ro.png'; x = 718; y = 68; width = $ro.Width; height = $ro.Height; label = 'র (body)' }

# 5. dot_nukta.png (yellow pixels only)
$dotFilter = {
  param($p)
  ($p.A -gt 10) -and (($p.B -lt 170) -or (($p.R - $p.B) -gt 50))
}
$dot = Copy-Crop 749 303 833 387 0 $dotFilter
Save-Png $dot (Join-Path $outDir 'dot_nukta.png')
$manifestElements += [ordered]@{ id = 'dot_nukta'; file = 'dot_nukta.png'; x = 749; y = 303; width = $dot.Width; height = $dot.Height; label = 'র (nukta dot)' }

# 6. char_a2_bowl.png (complete white circle by mirroring left half localX=0..127 -> 128..254)
$a2 = New-BlankBitmap 255 255
for ($ly = 0; $ly -lt 255; $ly++) {
  $sy = 63 + $ly
  for ($lx = 0; $lx -le 127; $lx++) {
    $sx = 1047 + $lx
    $p = $src.GetPixel($sx, $sy)
    if ($p.A -gt 0 -and $p.B -gt 180) {
      $a2.SetPixel($lx, $ly, $p)
      if ($lx -lt 127) {
        $a2.SetPixel(254 - $lx, $ly, $p)
      }
    }
  }
}
Save-Png $a2 (Join-Path $outDir 'char_a2_bowl.png')
$manifestElements += [ordered]@{ id = 'char_a2_bowl'; file = 'char_a2_bowl.png'; x = 1047; y = 63; width = $a2.Width; height = $a2.Height; label = 'a (bowl ring)' }

# 7. pencil.svg and pencil.png (exact vector shapes from app-icon.svg)
$pencilSvg = @'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="44 -51.5 17.5 66.7" width="86" height="325">
  <path d="M44 -45Q44 -51.500 50.5 -51.500H55.0Q61.5 -51.500 61.5 -45V-9H44Z" fill="#FFE645"/>
  <path d="M55.2 -51.500H55.0Q61.5 -51.500 61.5 -45V-9H55.2Z" fill="#F2C61B"/>
  <rect x="44" y="-41.5" width="17.5" height="4.6" rx="0" fill="#FFFFFF"/>
  <path d="M44 -9.500Q46.9 -13 49.8 -9.500Q52.75 -13 55.7 -9.500Q58.6 -13 61.5 -9.500L52.75 15.200Z" fill="#FFFFFF"/>
  <path d="M49.7 6.600H55.8L52.75 15.200Z" fill="#10201A"/>
</svg>
'@
[System.IO.File]::WriteAllText((Join-Path $outDir 'pencil.svg'), $pencilSvg.Trim() + "`n", (New-Object System.Text.UTF8Encoding($false)))

$pencil = Render-PencilPng 86 325
Save-Png $pencil (Join-Path $outDir 'pencil.png')
$manifestElements += [ordered]@{ id = 'pencil'; file = 'pencil.png'; svgFile = 'pencil.svg'; x = 1261; y = 63; width = $pencil.Width; height = $pencil.Height; label = 'Pencil' }

# 8. char_u.png
$u = Copy-Crop 1381 74 1620 319 0 $null
Save-Png $u (Join-Path $outDir 'char_u.png')
$manifestElements += [ordered]@{ id = 'char_u'; file = 'char_u.png'; x = 1381; y = 74; width = $u.Width; height = $u.Height; label = 'u (aust)' }

# 9. char_s.png
$s = Copy-Crop 1652 68 1864 320 0 $null
Save-Png $s (Join-Path $outDir 'char_s.png')
$manifestElements += [ordered]@{ id = 'char_s'; file = 'char_s.png'; x = 1652; y = 68; width = $s.Width; height = $s.Height; label = 's (aust)' }

# 10. char_t.png
$t = Copy-Crop 1872 12 2065 319 0 $null
Save-Png $t (Join-Path $outDir 'char_t.png')
$manifestElements += [ordered]@{ id = 'char_t'; file = 'char_t.png'; x = 1872; y = 12; width = $t.Width; height = $t.Height; label = 't (aust)' }

# Write manifest.json
$manifest = [ordered]@{
  canvasWidth = $W
  canvasHeight = $H
  source = 'assets/logo/logo-on-green.png'
  elements = $manifestElements
}
$manifestJson = $manifest | ConvertTo-Json -Depth 5
[System.IO.File]::WriteAllText((Join-Path $outDir 'manifest.json'), $manifestJson + "`n", (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Wrote 10 elements + pencil.svg + manifest.json to $outDir"

# Debug 1: elements-contact-sheet.png (5x2 grid on #0F7039)
$cellW = 360; $cellH = 300; $cols = 5; $rows = 2; $pad = 24
$sheetW = $cols * $cellW + ($cols + 1) * $pad
$sheetH = $rows * $cellH + ($rows + 1) * $pad + 60
$sheet = New-BlankBitmap $sheetW $sheetH
$sg = [System.Drawing.Graphics]::FromImage($sheet)
$sg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$sg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$sg.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
$sg.Clear([System.Drawing.ColorTranslator]::FromHtml('#0F7039'))

$titleFont = New-Object System.Drawing.Font('Segoe UI', 20, [System.Drawing.FontStyle]::Bold)
$labelFont = New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)
$metaFont = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Regular)
$whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
$mutedBrush = New-Object System.Drawing.SolidBrush([System.Drawing.ColorTranslator]::FromHtml('#D3F2DD'))
$cardBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(40, 0, 0, 0))
$borderPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(90, 211, 242, 221), 1.5)

$sg.DrawString('Amraust Logo — All 10 Separated Elements', $titleFont, $whiteBrush, [float]$pad, 18.0)

$bitmaps = @($matra, $a1, $m, $ro, $dot, $a2, $pencil, $u, $s, $t)
for ($i = 0; $i -lt $manifestElements.Count; $i++) {
  $el = $manifestElements[$i]
  $bm = $bitmaps[$i]
  $col = $i % $cols
  $row = [int][Math]::Floor($i / $cols)
  $cx = $pad + $col * ($cellW + $pad)
  $cy = 60 + $pad + $row * ($cellH + $pad)
  $sg.FillRectangle($cardBrush, $cx, $cy, $cellW, $cellH)
  $sg.DrawRectangle($borderPen, $cx, $cy, $cellW, $cellH)

  $maxW = $cellW - 40
  $maxH = $cellH - 86
  $scale = [Math]::Min($maxW / [double]$bm.Width, $maxH / [double]$bm.Height)
  if ($scale -gt 2.2) { $scale = 2.2 }
  $dw = [int][Math]::Round($bm.Width * $scale)
  $dh = [int][Math]::Round($bm.Height * $scale)
  $dx = $cx + [int](($cellW - $dw) / 2)
  $dy = $cy + 20 + [int](($maxH - $dh) / 2)
  $sg.DrawImage($bm, $dx, $dy, $dw, $dh)

  $sg.DrawString("$($i+1). $($el.id)", $labelFont, $whiteBrush, [float]($cx + 14), [float]($cy + $cellH - 54))
  $sg.DrawString("$($el.width)x$($el.height) @ ($($el.x), $($el.y))", $metaFont, $mutedBrush, [float]($cx + 14), [float]($cy + $cellH - 30))
}
Save-Png $sheet (Join-Path $debugDir 'elements-contact-sheet.png')

# Debug 2: reassembled-check.png (original top, reassembled bottom)
$checkPad = 60
$checkW = $W + $checkPad * 2
$checkH = $H * 2 + $checkPad * 3 + 80
$check = New-BlankBitmap $checkW $checkH
$cg = [System.Drawing.Graphics]::FromImage($check)
$cg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$cg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$cg.Clear([System.Drawing.ColorTranslator]::FromHtml('#0F7039'))

$cg.DrawString('ORIGINAL: assets/logo/logo-on-green.png', $titleFont, $mutedBrush, [float]$checkPad, 22.0)
$cg.DrawImage($src, $checkPad, 64, $W, $H)

$yOff = 64 + $H + $checkPad + 24
$cg.DrawString('REASSEMBLED FROM 10 SEPARATED ELEMENTS (matra & pencil on top)', $titleFont, $mutedBrush, [float]$checkPad, [float]($yOff - 40))

# Draw order: letters first, matra on top of a1/m/ro, pencil on top of a2_bowl
$order = @('char_a1', 'char_m', 'char_ro', 'dot_nukta', 'matra', 'char_a2_bowl', 'pencil', 'char_u', 'char_s', 'char_t')
$map = @{}
for ($i = 0; $i -lt $manifestElements.Count; $i++) { $map[$manifestElements[$i].id] = @{ el = $manifestElements[$i]; bm = $bitmaps[$i] } }
foreach ($id in $order) {
  $entry = $map[$id]
  $cg.DrawImage($entry.bm, $checkPad + $entry.el.x, $yOff + $entry.el.y, $entry.el.width, $entry.el.height)
}
Save-Png $check (Join-Path $debugDir 'reassembled-check.png')

# Cleanup
$sg.Dispose(); $sheet.Dispose()
$cg.Dispose(); $check.Dispose()
$titleFont.Dispose(); $labelFont.Dispose(); $metaFont.Dispose()
$whiteBrush.Dispose(); $mutedBrush.Dispose(); $cardBrush.Dispose(); $borderPen.Dispose()
foreach ($bm in $bitmaps) { $bm.Dispose() }
$src.Dispose()
Write-Host "Wrote debug sheets to $debugDir"
