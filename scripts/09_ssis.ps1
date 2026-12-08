#requires -Version 7
<#
  Fase 5 - Paquete SSIS SC360_Carga_DW: generación opcional y ejecución con dtexec.
  -Generar: crea ssis/SC360_Carga_DW.dtsx con el modelo de objetos de SSIS (scripts/ssis/generar_paquete_ssis.ps1).
  Ejecuta el paquete -Ejecuciones veces con dtexec y verifica el DW contra las fuentes (sql/dw/10_verificar_carga.sql).
  Si existe el proyecto de Visual Studio (ssis/SC360_SSIS), ejecuta el paquete del proyecto.
  Requisito: staging cargado por KNIME. Uso: pwsh scripts/09_ssis.ps1 [-Generar] [-Ejecuciones 2]
  Evidencia: evidencias/fase5/ejecucion_ssis.txt
#>
param([switch]$Generar, [ValidateRange(0, 3)][int]$Ejecuciones = 1)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$cfg   = Get-Sc360Config
$db    = $cfg['SQL_DB_DW']; $stg = $cfg['SQL_DB_STAGING']; $op = $cfg['SQL_DB_OPERACIONAL']
$evDir = Join-Path $raiz 'evidencias\fase5'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null
$dtexec = Get-ChildItem -Path 'C:\Program Files\Microsoft SQL Server\*\DTS\Binn\DTExec.exe' -ErrorAction SilentlyContinue |
    Sort-Object { [int]($_.FullName -replace '.*Microsoft SQL Server\\(\d+)\\.*', '$1') } -Descending | Select-Object -First 1
if (-not $dtexec) { throw 'No se encontró DTExec.exe' }
$paqueteRaiz     = Join-Path $raiz 'ssis\SC360_SSIS\SC360_Carga_DW.dtsx'
$paqueteProyecto = Join-Path $raiz 'ssis\SC360_SSIS\SC360_Carga_DW.dtsx'

if ($Generar) {
    Write-Host '[SSIS] Generando el paquete con el modelo de objetos de SSIS (Windows PowerShell 5.1)...' -ForegroundColor Cyan
    New-Item -ItemType Directory -Path (Split-Path -Parent $paqueteRaiz) -Force | Out-Null
    $gen = Join-Path $PSScriptRoot 'ssis\generar_paquete_ssis.ps1'
    $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gen -Salida $paqueteRaiz -Servidor $cfg['SQL_SERVER'] -BaseOperacional $op -BaseDw $db -ArchivoConsulta (Join-Path $raiz 'sql\ssis\01_fuente_operacional.sql') 2>&1
    $texto = ($o | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $texto -notmatch 'PAQUETE_OK') { throw "La generación del paquete falló:`n$texto" }
    Write-Host "        $(($texto -split "`n" | Where-Object { $_ -match 'PAQUETE_OK' }) -join '')" -ForegroundColor Green
}
if ($Generar) { & (Join-Path $PSScriptRoot 'ssis\generar_proyecto_ssis.ps1') | Out-Host }
$paquete = if (Test-Path -LiteralPath $paqueteProyecto) { $paqueteProyecto } else { $paqueteRaiz }
if (-not (Test-Path -LiteralPath $paquete)) { throw "No existe el paquete $paquete (usar -Generar)" }

Write-Host "[SSIS] Validando $paquete con $($dtexec.FullName)..." -ForegroundColor Cyan
$val = & $dtexec.FullName /File $paquete /Validate /Reporting EW 2>&1
$codVal = $LASTEXITCODE
($val | Out-String) | Set-Content -LiteralPath (Join-Path $evDir 'dtexec_validacion.txt') -Encoding utf8NoBOM

$corridas = for ($i = 1; $i -le $Ejecuciones; $i++) {
    Write-Host "[SSIS] Ejecución $i de $Ejecuciones con dtexec..." -ForegroundColor Cyan
    $previa = [int](Get-Sc360SqlValor -Base $db -Consulta 'SELECT ISNULL(MAX(id_ejecucion), 0) FROM ctl.Ejecucion_ETL')
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $salida = & $dtexec.FullName /File $paquete /Reporting EW 2>&1
    $codigo = $LASTEXITCODE
    $seg = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    ($salida | Out-String) | Set-Content -LiteralPath (Join-Path $evDir "dtexec_ejecucion_$i.txt") -Encoding utf8NoBOM
    $ej = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT TOP (1) id_ejecucion AS Id, proceso AS Proceso, tipo_carga AS Tipo, estado AS Estado, mensaje AS Mensaje FROM ctl.Ejecucion_ETL WHERE id_ejecucion > $previa ORDER BY id_ejecucion DESC")
    $ej = if ($ej) { $ej[0] } else { [pscustomobject]@{ Id = 0; Proceso = ''; Tipo = ''; Estado = 'SIN REGISTRO'; Mensaje = '' } }
    $ctrl = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT fuente AS Fuente, destino AS Destino, extraidos AS Extraidos, duplicados AS Duplicados, corregidos AS Corregidos, rechazados AS Rechazados, validos AS Validos, insertados AS Insertados, actualizados AS Actualizados, sin_cambios AS SinCambios, cargados AS Cargados FROM ctl.Control_Carga WHERE id_ejecucion = $($ej.Id) ORDER BY destino, fuente")
    $fv = @($ctrl | Where-Object Destino -eq 'dw.Fact_Ventas')
    $verif = @(Invoke-Sc360Sql -Archivo (Join-Path $raiz 'sql\dw\10_verificar_carga.sql') -Variables @{ DB = $db; STG = $stg; OP = $op } | Where-Object { $_ -match '\|' } | ForEach-Object {
        $c = $_.Split('|'); [pscustomobject]@{ Prueba = $c[0]; Esperado = $c[1]; Obtenido = $c[2]; Estado = $(if ($c[1] -eq $c[2]) { 'OK' } else { 'FALLA' }) }
    })
    [pscustomobject]@{
        Corrida = $i; CodigoDtexec = $codigo; Segundos = $seg; Ejecucion = $ej.Id; Proceso = $ej.Proceso; Tipo = $ej.Tipo; Estado = $ej.Estado
        VentasInsertadas = [int](($fv | Measure-Object Insertados -Sum).Sum); VentasActualizadas = [int](($fv | Measure-Object Actualizados -Sum).Sum); VentasSinCambios = [int](($fv | Measure-Object SinCambios -Sum).Sum)
        Control = $ctrl; Verificacion = $verif; Mensaje = $ej.Mensaje
        Errores = @($salida | ForEach-Object { "$_" } | Where-Object { $_ -match 'Error:|Code: 0x' } | Select-Object -First 10)
    }
}

function P([string]$prueba, $esperado, $obtenido) { [pscustomobject]@{ Prueba = $prueba; Esperado = "$esperado"; Obtenido = "$obtenido"; Estado = $(if ("$esperado" -eq "$obtenido") { 'OK' } else { 'FALLA' }) } }
$pruebas = [System.Collections.Generic.List[object]]::new()
$pruebas.Add((P 'Validación del paquete con dtexec (código de salida)' 0 $codVal))
foreach ($c in $corridas) {
    $pruebas.Add((P "Ejecución $($c.Corrida): código de salida de dtexec" 0 $c.CodigoDtexec))
    $pruebas.Add((P "Ejecución $($c.Corrida): registrada por el paquete SSIS" 'SC360_Carga_DW' $c.Proceso))
    $pruebas.Add((P "Ejecución $($c.Corrida): estado" 'EXITOSA' $c.Estado))
    foreach ($v in $c.Verificacion) { $pruebas.Add((P "Ejecución $($c.Corrida) ($($c.Tipo)): $($v.Prueba)" $v.Esperado $v.Obtenido)) }
    if ($c.Corrida -gt 1) {
        $pruebas.Add((P "Ejecución $($c.Corrida): líneas de venta insertadas en la reejecución" 0 $c.VentasInsertadas))
        $pruebas.Add((P "Ejecución $($c.Corrida): líneas sin cambios = total de Fact_Ventas" ($c.VentasInsertadas + $c.VentasActualizadas + $c.VentasSinCambios) $c.VentasSinCambios))
    }
}
$ok = -not ($pruebas | Where-Object Estado -ne 'OK')

$w = 220
$txt = @(
    "=== EJECUCION DEL PAQUETE SSIS - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Paquete: $paquete | dtexec: $($dtexec.FullName) | DW: $($cfg['SQL_SERVER'])/$db",
    '', '--- EJECUCIONES ---', ($corridas | Format-Table Corrida, CodigoDtexec, Segundos, Ejecucion, Tipo, Estado, VentasInsertadas, VentasActualizadas, VentasSinCambios -AutoSize | Out-String -Width $w).Trim()
)
foreach ($c in $corridas) { $txt += @('', "--- CONTROL DE CARGA (ejecución $($c.Corrida), $($c.Tipo)) ---", ($c.Control | Format-Table -AutoSize | Out-String -Width $w).Trim()) }
$txt += @('', '--- PRUEBAS ---', ($pruebas | Format-Table -AutoSize | Out-String -Width $w).Trim())
$errs = @($corridas | ForEach-Object Errores | Where-Object { $_ })
if ($errs) { $txt += @('', '--- ERRORES DE DTEXEC ---') + $errs }
$txt += @('', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })")
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'ejecucion_ssis.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{ Ok = $ok; Paquete = $paquete; CodigoValidacion = $codVal; Corridas = $corridas; Pruebas = $pruebas }
if (-not $ok) { exit 1 }
