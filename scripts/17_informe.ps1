#requires -Version 7
<#
  Fase 11 - Informe técnico: genera docs/informe_tecnico.md y docs/informe_tecnico.pdf.
  Combina docs/informe/informe.plantilla.md con los datos de docs/informe/portada.json, inserta el índice
  y las figuras de evidencias/, y convierte el resultado a PDF con Microsoft Edge sin interfaz.
  Uso: pwsh scripts/17_informe.ps1
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz   = Get-Sc360Raiz
$dirInf = Join-Path $raiz 'docs\informe'
$md     = Join-Path $raiz 'docs\informe_tecnico.md'
$html   = Join-Path $raiz 'docs\informe_tecnico.html'
$pdf    = Join-Path $raiz 'docs\informe_tecnico.pdf'

$texto = Get-Content -LiteralPath (Join-Path $dirInf 'informe.plantilla.md') -Raw -Encoding utf8
$portada = Get-Content -LiteralPath (Join-Path $dirInf 'portada.json') -Raw -Encoding utf8 | ConvertFrom-Json
foreach ($p in $portada.PSObject.Properties) { $texto = $texto.Replace("{{$($p.Name)}}", "$($p.Value)") }

$ctx = @{ Figura = 0; Faltantes = [System.Collections.Generic.List[string]]::new() }
$texto = [regex]::Replace($texto, '\{\{IMG:([^|}]+)\|([^}]+)\}\}', [System.Text.RegularExpressions.MatchEvaluator]{
    param($m)
    $rel = $m.Groups[1].Value.Trim()
    if (-not (Test-Path -LiteralPath (Join-Path $raiz "evidencias\$rel"))) { $ctx.Faltantes.Add($rel); return '' }
    $ctx.Figura++
    "![Figura $($ctx.Figura)](../evidencias/$rel)`n`n*Figura $($ctx.Figura). $($m.Groups[2].Value.Trim())*"
})
$figurasMl = foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $raiz 'evidencias\fase8') -Filter '*.png' -ErrorAction SilentlyContinue | Sort-Object Name)) {
    $ctx.Figura++
    $nombre = ($f.BaseName -replace '_', ' ')
    "![Figura $($ctx.Figura)](../evidencias/fase8/$($f.Name))`n`n*Figura $($ctx.Figura). K-Means: $nombre*"
}
$texto = $texto.Replace('{{IMG_FASE8}}', ($figurasMl -join "`n`n"))

$titulos = @([regex]::Matches($texto, '(?m)^## (.+)$') | ForEach-Object { $_.Groups[1].Value.Trim() } | Where-Object { $_ -ne 'Índice' })
$texto = $texto.Replace('{{INDICE}}', (($titulos | ForEach-Object { "- $_" }) -join "`n"))
Set-Content -LiteralPath $md -Value $texto -Encoding utf8NoBOM
& (Join-Path $PSScriptRoot 'formatear_md.ps1') -Rutas $md | Out-Null

$cuerpo = (ConvertFrom-Markdown -Path $md).Html
$corte = $cuerpo.IndexOf('<h2')
if ($corte -gt 0) { $cuerpo = '<section class="portada">' + $cuerpo.Substring(0, $corte) + '</section>' + $cuerpo.Substring($corte) }
$segundo = $cuerpo.IndexOf('<h2', $cuerpo.IndexOf('<h2') + 3)
if ($segundo -gt 0) { $cuerpo = $cuerpo.Insert($segundo, '<div class="salto"></div>') }
$css = Get-Content -LiteralPath (Join-Path $dirInf 'estilo.css') -Raw -Encoding utf8
$documento = "<!DOCTYPE html><html lang=`"es`"><head><meta charset=`"utf-8`"><title>SmartCommerce 360 - Informe técnico</title><style>$css</style></head><body>$cuerpo</body></html>"
Set-Content -LiteralPath $html -Value $documento -Encoding utf8NoBOM

$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'No se encontró Microsoft Edge para generar el PDF' }
if (Test-Path $pdf) { Remove-Item -LiteralPath $pdf -Force }
$perfil = Join-Path $env:TEMP 'sc360_edge_pdf'
$url = 'file:///' + ($html -replace '\\', '/')
Start-Process -FilePath $edge -ArgumentList @('--headless=new', '--disable-gpu', '--no-first-run', "--user-data-dir=$perfil", '--no-pdf-header-footer', "--print-to-pdf=$pdf", $url) -Wait -WindowStyle Hidden
for ($i = 0; $i -lt 30 -and -not (Test-Path $pdf); $i++) { Start-Sleep -Seconds 1 }
if (-not (Test-Path $pdf)) { throw 'Edge no generó el PDF' }
$bytes = [System.IO.File]::ReadAllBytes($pdf)
$paginas = [regex]::Matches([System.Text.Encoding]::ASCII.GetString($bytes), '/Type\s*/Page[^s]').Count
$pendientes = @([regex]::Matches($texto, '\[completar[^\]]*\]') | ForEach-Object { $_.Value }) | Select-Object -Unique
$sinReemplazar = [regex]::Matches($texto, '\{\{[^}]+\}\}').Count
[pscustomobject]@{
    Secciones = $titulos.Count; Figuras = $ctx.Figura; FigurasFaltantes = @($ctx.Faltantes)
    Paginas = $paginas; KB = [math]::Round($bytes.Length / 1KB); Pendientes = @($pendientes); SinReemplazar = $sinReemplazar
}
