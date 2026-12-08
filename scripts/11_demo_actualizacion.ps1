#requires -Version 7
<#
  Fase 7 - Demostración de actualización del dashboard.
  -Agregar : inserta una venta de prueba en la fuente operacional (SQL Server), ejecuta el paquete SSIS
             (carga incremental) y devuelve los indicadores del DW antes y después.
  -Revertir: elimina la venta de prueba de la fuente y del DW y verifica el DW contra las fuentes con SSIS.
  Después de cada paso, pulsar Actualizar en Power BI para ver los indicadores del DW.
  Uso: pwsh scripts/11_demo_actualizacion.ps1 -Agregar | -Revertir
#>
param([switch]$Agregar, [switch]$Revertir)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$cfg = Get-Sc360Config
$op  = $cfg['SQL_DB_OPERACIONAL']; $db = $cfg['SQL_DB_DW']
$idVenta = 'SV-DEMO-0001'; $idDetalle = 'SD-DEMO-0001'
function Kpi {
    @(Get-Sc360SqlTabla -Base $db -Consulta 'SELECT CAST(SUM(TotalNeto) AS decimal(18,2)) AS IngresosNetos, SUM(Cantidad) AS UnidadesVendidas, COUNT(DISTINCT sk_cliente) AS ClientesConCompras, CAST(SUM(MargenComercial) AS decimal(18,2)) AS MargenComercial, COUNT(DISTINCT IdVenta) AS CantidadDeVentas FROM bi.Ventas')[0]
}
if (-not ($Agregar -xor $Revertir)) { throw 'Indicar -Agregar o -Revertir' }
$antes = Kpi
if ($Agregar) {
    if ((Get-Sc360SqlValor -Base $op -Consulta "SELECT COUNT(*) FROM dbo.ventas WHERE id_venta = '$idVenta'") -eq '0') {
        Invoke-Sc360Sql -Base $op -Consulta "INSERT INTO dbo.ventas (id_venta, id_cliente, id_sucursal, fecha) VALUES ('$idVenta', 'C0001', 'S01', '2026-11-30'); INSERT INTO dbo.detalle_ventas (id_detalle, id_venta, id_producto, cantidad, precio_unitario, descuento, costo_unitario) SELECT '$idDetalle', '$idVenta', p.id_producto, 10, p.precio_lista, 0.10, p.costo_lista FROM [$db].dw.Dim_Producto p WHERE p.id_producto = 'P001';" | Out-Null
    }
    Write-Host 'Venta de prueba agregada en la fuente operacional; ejecutando SSIS...' -ForegroundColor Cyan
} else {
    Invoke-Sc360Sql -Base $op -Consulta "DELETE FROM dbo.detalle_ventas WHERE id_venta = '$idVenta'; DELETE FROM dbo.ventas WHERE id_venta = '$idVenta';" | Out-Null
    Invoke-Sc360Sql -Base $db -Consulta "DELETE FROM dw.Fact_Ventas WHERE sistema_origen = 'SQLSERVER' AND id_venta_origen = '$idVenta';" | Out-Null
    Write-Host 'Venta de prueba eliminada de la fuente y del DW; verificando con SSIS...' -ForegroundColor Cyan
}
$ssis = & (Join-Path $PSScriptRoot '09_ssis.ps1') -Ejecuciones 1
$despues = Kpi
$c = $ssis.Corridas[0]
[pscustomobject]@{
    Ok = $ssis.Ok; Modo = $(if ($Agregar) { 'Agregar' } else { 'Revertir' }); Insertadas = $c.VentasInsertadas; Ejecucion = $c.Ejecucion
    Antes = $antes; Despues = $despues; Pruebas = @($ssis.Pruebas).Count
}
