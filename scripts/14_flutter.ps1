#requires -Version 7
<#
  Fase 10 - Aplicación Flutter (app/) que consume la API REST.
  Sin parámetros: dependencias, análisis estático, pruebas y compilación web (verificación del código).
  -Ejecutar: levanta la API en otra ventana si no está activa y ejecuta la app en -Dispositivo
             (chrome por defecto; windows, o el id de un emulador listado por: flutter devices).
  Uso: pwsh scripts/14_flutter.ps1 [-Ejecutar] [-Dispositivo chrome]
  Evidencia: evidencias/fase10/flutter.txt
#>
param([switch]$Ejecutar, [string]$Dispositivo = 'chrome')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$app   = Join-Path $raiz 'app'
$evDir = Join-Path $raiz 'evidencias\fase10'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter no está en el PATH' }

if ($Ejecutar) {
    $puerto = $cfg['API_PORT'] ?? '8000'
    $activa = try { (Invoke-WebRequest "http://127.0.0.1:$puerto/api/v1/salud" -TimeoutSec 3 -SkipHttpErrorCheck).StatusCode -eq 200 } catch { $false }
    if (-not $activa) {
        Write-Host 'La API no está activa: levantándola en otra ventana...' -ForegroundColor Cyan
        Start-Process pwsh -ArgumentList '-NoProfile', '-NoExit', '-File', (Join-Path $PSScriptRoot '13_api.ps1'), '-Iniciar'
        for ($i = 0; $i -lt 60 -and -not $activa; $i++) {
            Start-Sleep -Seconds 1
            $activa = try { (Invoke-WebRequest "http://127.0.0.1:$puerto/api/v1/salud" -TimeoutSec 3 -SkipHttpErrorCheck).StatusCode -eq 200 } catch { $false }
        }
        if (-not $activa) { Write-Host 'La API todavía no responde; la app mostrará el estado de error de conexión.' -ForegroundColor Yellow }
    }
    Write-Host "Ejecutando la app en '$Dispositivo' (q para salir, r para recargar)..." -ForegroundColor Green
    Push-Location $app
    try { & flutter run -d $Dispositivo } finally { Pop-Location }
    return
}

function Paso([string]$nombre, [string[]]$argumentos) {
    Write-Host "[Flutter] $nombre..." -ForegroundColor Cyan
    Push-Location $app
    try { $o = & flutter @argumentos 2>&1; $c = $LASTEXITCODE } finally { Pop-Location }
    [pscustomobject]@{ Paso = $nombre; Codigo = $c; Salida = (($o | ForEach-Object { "$_" }) -join "`n") }
}
$version = (& flutter --version 2>&1 | Select-Object -First 1 | Out-String).Trim()
$pasos = [System.Collections.Generic.List[object]]::new()
if (-not (Select-String -LiteralPath (Join-Path $app 'pubspec.yaml') -Pattern '^\s+http:' -Quiet)) { $pasos.Add((Paso 'Dependencia http (flutter pub add http)' @('pub', 'add', 'http'))) }
foreach ($p in @(
    ,@('Dependencias (flutter pub get)', @('pub', 'get'))
    ,@('Análisis estático (flutter analyze)', @('analyze', '--no-fatal-infos'))
    ,@('Pruebas (flutter test)', @('test'))
    ,@('Compilación web (flutter build web)', @('build', 'web', '--release'))
)) {
    $r = Paso $p[0] $p[1]
    $pasos.Add($r)
    if ($r.Codigo -ne 0) { break }
}
$ok = -not ($pasos | Where-Object Codigo -ne 0) -and $pasos.Count -ge 4
$analisis = ($pasos | Where-Object Paso -like 'Análisis*' | Select-Object -First 1).Salida
$pruebas  = ($pasos | Where-Object Paso -like 'Pruebas*' | Select-Object -First 1).Salida
$txt = @(
    "=== APLICACION FLUTTER - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===", $version, '',
    ($pasos | Format-Table Paso, Codigo -AutoSize | Out-String -Width 200).Trim(),
    '', '--- ANALISIS ESTATICO (ultimas lineas) ---', ((($analisis -split "`n") | Select-Object -Last 25) -join "`n"),
    '', '--- PRUEBAS (ultimas lineas) ---', ((($pruebas -split "`n") | Select-Object -Last 40) -join "`n"),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
$fallo = $pasos | Where-Object Codigo -ne 0 | Select-Object -First 1
if ($fallo) { $txt += @('', "--- SALIDA DEL PASO CON FALLA: $($fallo.Paso) ---", ((($fallo.Salida -split "`n") | Select-Object -Last 60) -join "`n")) }
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'flutter.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")
[pscustomobject]@{ Ok = $ok; Version = $version; Pasos = $pasos }
if (-not $ok) { exit 1 }
