# Generates results/before_vs_after_chart.png from results/summary.json
# Uses built-in .NET System.Drawing (no Python packages required on Windows).

param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$summaryPath = Join-Path $ProjectRoot "results\summary.json"
$outPath = Join-Path $ProjectRoot "results\before_vs_after_chart.png"
$summary = Get-Content -Raw $summaryPath | ConvertFrom-Json

$width = 1280
$height = 480
$bmp = New-Object System.Drawing.Bitmap $width, $height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

# Colors
$bgBrush       = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(248, 250, 252))
$cardBrush     = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
$cardPen       = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(226, 232, 240)), 1.5
$gridPen       = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(241, 245, 249)), 1
$axisPen       = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(148, 163, 184)), 1.5
$beforeBrush   = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(239, 68, 68))
$afterBrush    = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(16, 185, 129))
$beforeText    = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(185, 28, 28))
$afterText     = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(4, 120, 87))
$titleBrush    = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(15, 23, 42))
$subBrush      = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(71, 85, 105))
$mutedBrush    = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(100, 116, 139))

# Fonts
$fMainTitle    = New-Object System.Drawing.Font "Segoe UI", 16, ([System.Drawing.FontStyle]::Bold)
$fSubTitle     = New-Object System.Drawing.Font "Segoe UI", 9.5, ([System.Drawing.FontStyle]::Regular)
$fLegend       = New-Object System.Drawing.Font "Segoe UI", 9.5, ([System.Drawing.FontStyle]::Bold)
$fPanelTitle   = New-Object System.Drawing.Font "Segoe UI", 11.5, ([System.Drawing.FontStyle]::Bold)
$fAxis         = New-Object System.Drawing.Font "Segoe UI", 8.5, ([System.Drawing.FontStyle]::Regular)
$fValue        = New-Object System.Drawing.Font "Segoe UI", 8.5, ([System.Drawing.FontStyle]::Bold)
$fXLabel       = New-Object System.Drawing.Font "Segoe UI", 9.5, ([System.Drawing.FontStyle]::Bold)

$centerFmt = New-Object System.Drawing.StringFormat
$centerFmt.Alignment = [System.Drawing.StringAlignment]::Center
$rightFmt = New-Object System.Drawing.StringFormat
$rightFmt.Alignment = [System.Drawing.StringAlignment]::Far

# Background & Header
$g.FillRectangle($bgBrush, 0, 0, $width, $height)
$g.DrawString("OrderAPI LoadTest: BEFORE vs. AFTER SQL Composite Index", $fMainTitle, $titleBrush, ($width / 2), 18, $centerFmt)
$g.DrawString("Spring Boot 3.4 + MySQL 8 (10,000 orders)  |  Apache JMeter 5.6.3  |  Actual Executed Runs", $fSubTitle, $subBrush, ($width / 2), 48, $centerFmt)

# Legend
$g.FillRectangle($beforeBrush, 455, 76, 16, 13)
$g.DrawString("BEFORE (No Index)", $fLegend, $subBrush, 478, 74)
$g.FillRectangle($afterBrush, 650, 76, 16, 13)
$g.DrawString("AFTER (Composite Index)", $fLegend, $subBrush, 673, 74)

function Draw-Panel {
    param(
        [float]$X0, [float]$Y0, [float]$W, [float]$H,
        [string]$Title, [string]$Note,
        [double[]]$BeforeVals, [double[]]$AfterVals
    )
    $g.FillRectangle($cardBrush, $X0, $Y0, $W, $H)
    $g.DrawRectangle($cardPen, $X0, $Y0, $W, $H)
    $g.DrawString($Title, $fPanelTitle, $titleBrush, ($X0 + $W / 2), ($Y0 + 14), $centerFmt)

    $padL = 62; $padR = 18; $padT = 48; $padB = 56
    $px = $X0 + $padL; $py = $Y0 + $padT
    $pw = $W - $padL - $padR; $ph = $H - $padT - $padB

    $maxVal = 1.0
    foreach ($v in ($BeforeVals + $AfterVals)) { if ($v -gt $maxVal) { $maxVal = $v } }
    $yMax = $maxVal * 1.24

    for ($step = 0; $step -le 4; $step++) {
        $frac = $step / 4.0
        $val = $yMax * $frac
        $gy = $py + $ph - ($frac * $ph)
        $g.DrawLine($gridPen, $px, $gy, ($px + $pw), $gy)
        $lbl = if ($yMax -ge 10) { "{0:N0}" -f $val } else { "{0:N1}" -f $val }
        $g.DrawString($lbl, $fAxis, $mutedBrush, ($px - 8), ($gy - 7), $rightFmt)
    }
    $g.DrawLine($axisPen, $px, ($py + $ph), ($px + $pw), ($py + $ph))

    $users = @(5, 50, 100)
    $groupW = $pw / 3.0
    $barW = $groupW * 0.30
    $gap = 8

    for ($i = 0; $i -lt 3; $i++) {
        $cx = $px + ($i * $groupW) + ($groupW / 2.0)
        $bv = $BeforeVals[$i]; $av = $AfterVals[$i]
        $bh = [Math]::Max(($bv / $yMax) * $ph, 2)
        $ah = [Math]::Max(($av / $yMax) * $ph, 2)

        $bx = $cx - $barW - ($gap / 2.0)
        $ax = $cx + ($gap / 2.0)
        $by = $py + $ph - $bh
        $ay = $py + $ph - $ah

        $g.FillRectangle($beforeBrush, $bx, $by, $barW, $bh)
        $g.FillRectangle($afterBrush, $ax, $ay, $barW, $ah)

        $bLbl = if ($bv -lt 100) { "{0:N1}" -f $bv } else { "{0:N0}" -f $bv }
        $aLbl = if ($av -lt 100) { "{0:N1}" -f $av } else { "{0:N0}" -f $av }
        $g.DrawString($bLbl, $fValue, $beforeText, ($bx + $barW / 2.0), ($by - 17), $centerFmt)
        $g.DrawString($aLbl, $fValue, $afterText, ($ax + $barW / 2.0), ($ay - 17), $centerFmt)

        $g.DrawString("$($users[$i]) Users", $fXLabel, $subBrush, $cx, ($py + $ph + 8), $centerFmt)
    }
    $g.DrawString($Note, $fAxis, $mutedBrush, ($X0 + $W / 2), ($Y0 + $H - 22), $centerFmt)
}

$uKeys = @("5", "50", "100")
$avgB = $uKeys | ForEach-Object { [double]$summary.before.$_.avg_ms }
$avgA = $uKeys | ForEach-Object { [double]$summary.after.$_.avg_ms }
$p95B = $uKeys | ForEach-Object { [double]$summary.before.$_.p95_ms }
$p95A = $uKeys | ForEach-Object { [double]$summary.after.$_.p95_ms }
$rpsB = $uKeys | ForEach-Object { [double]$summary.before.$_.rps }
$rpsA = $uKeys | ForEach-Object { [double]$summary.after.$_.rps }

Draw-Panel 26 106 392 346 "Average Response Time" "milliseconds (lower is better)" $avgB $avgA
Draw-Panel 444 106 392 346 "p95 Latency" "milliseconds (lower is better)" $p95B $p95A
Draw-Panel 862 106 392 346 "Throughput" "requests/second (higher is better)" $rpsB $rpsA

$bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
Write-Output "Generated: $outPath"
