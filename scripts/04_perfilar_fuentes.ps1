#requires -Version 7
<#
  Fase 2 - Perfilado de los CSV originales y correspondencia de claves entre fuentes.
  Solo lectura: no modifica fuentes/generados. Las reglas son generales (tipos, rangos y
  existencia de claves) y no dependen de posiciones de filas.
  Requiere Odoo levantado y la base operacional cargada (scripts/03_sqlserver_operacional.ps1).
  Uso: pwsh scripts/04_perfilar_fuentes.ps1
  Evidencia: evidencias/fase2/perfil_fuentes.txt
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_comun.ps1')
$raiz  = Get-Sc360Raiz
$gen   = Join-Path $raiz 'fuentes\generados'
$evDir = Join-Path $raiz 'evidencias\fase2'
New-Item -ItemType Directory -Path $evDir -Force | Out-Null
$cfg  = Get-Sc360Config
$dbOp = $cfg['SQL_DB_OPERACIONAL']
$inv  = [System.Globalization.CultureInfo]::InvariantCulture

function NuevoSet($valores) { $s = [System.Collections.Generic.HashSet[string]]::new(); foreach ($v in $valores) { [void]$s.Add("$v") }; , $s }
function Txt($v) { "$v".Trim() }
function EsFecha($v) { $d = [datetime]::MinValue; [datetime]::TryParseExact((Txt $v), 'yyyy-MM-dd', $inv, [System.Globalization.DateTimeStyles]::None, [ref]$d) }
function EsEnteroPositivo($v) { $n = 0; [int]::TryParse((Txt $v), [System.Globalization.NumberStyles]::Integer, $inv, [ref]$n) -and $n -gt 0 }
function EnRango($v, [decimal]$min, [decimal]$max) { $n = [decimal]0; [decimal]::TryParse((Txt $v), [System.Globalization.NumberStyles]::Number, $inv, [ref]$n) -and $n -ge $min -and $n -le $max }
function Num($v) { [decimal]::Parse((Txt $v), [System.Globalization.NumberStyles]::Number, $inv) }
function SqlLista([string]$q) { @(Invoke-Sc360Sql -Base $dbOp -Consulta $q | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

# 1. Maestros de referencia desde la API de Odoo
try { $odoo = Connect-Sc360Odoo } catch { throw "No se pudo conectar a Odoo ($($_.Exception.Message)). Levantarlo con: pwsh scripts/01_odoo_levantar.ps1" }
$oCli  = @(Get-Sc360OdooEntidad $odoo 'clientes')
$oProd = @(Get-Sc360OdooEntidad $odoo 'productos')
$oSuc  = @(Get-Sc360OdooEntidad $odoo 'sucursales')
$oVen  = @(Get-Sc360OdooEntidad $odoo 'ventas')
$oDet  = @(Get-Sc360OdooEntidad $odoo 'detalles')
$setCli  = NuevoSet $oCli.id_cliente
$setProd = NuevoSet $oProd.id_producto
$setSuc  = NuevoSet $oSuc.id_sucursal
$precio = @{}; $costo = @{}
foreach ($p in $oProd) { $precio[$p.id_producto] = [math]::Round([decimal]$p.precio, 2); $costo[$p.id_producto] = [math]::Round([decimal]$p.costo, 2) }

# 2. CSV originales (solo lectura)
$hist = @(Import-Csv -LiteralPath (Join-Path $gen 'ventas_historicas.csv') -Encoding utf8)
$tend = @(Import-Csv -LiteralPath (Join-Path $gen 'tendencias.csv') -Encoding utf8)
$encabezados = [ordered]@{
    'ventas_historicas.csv' = $hist[0].PSObject.Properties.Name -join ', '
    'tendencias.csv'        = $tend[0].PSObject.Properties.Name -join ', '
}

# 3. Perfil por columna
function Perfil($filas, [string]$archivo) {
    foreach ($c in $filas[0].PSObject.Properties.Name) {
        $vals = @($filas | ForEach-Object { "$($_.$c)" })
        $t = @($vals.Where({ $_.Trim() -ne '' }).ForEach({ $_.Trim() }))
        $tipo = if (-not $t) { 'vacío' }
                elseif ($t.Where({ $_ -notmatch '^-?\d+$' }).Count -eq 0) { 'entero' }
                elseif ($t.Where({ $_ -notmatch '^-?\d+(\.\d+)?$' }).Count -eq 0) { 'decimal' }
                elseif ($t.Where({ $_ -notmatch '^\d{4}-\d{2}-\d{2}$' }).Count -eq 0) { 'fecha yyyy-MM-dd' }
                else { 'texto' }
        $fInv = 0; $min = '-'; $max = '-'
        if ($tipo -in 'entero', 'decimal') { $s = @($t.ForEach({ [decimal]::Parse($_, [System.Globalization.NumberStyles]::Number, $inv) }) | Sort-Object); $min = $s[0]; $max = $s[-1] }
        elseif ($tipo -like 'fecha*') { $fInv = $t.Where({ -not (EsFecha $_) }).Count; $s = @($t | Sort-Object); $min = $s[0]; $max = $s[-1] }
        [pscustomobject]@{
            Archivo = $archivo; Columna = $c; Tipo = $tipo; Vacios = $vals.Count - $t.Count
            ConEspacios = $vals.Where({ $_ -ne $_.Trim() }).Count; Distintos = (NuevoSet $t).Count
            FechasInvalidas = $fInv; Min = $min; Max = $max
        }
    }
}
$perfil = @(Perfil $hist 'ventas_historicas.csv') + @(Perfil $tend 'tendencias.csv')

# 4. Reglas de calidad (generales)
$camposHist = 'id_venta', 'id_detalle', 'id_cliente', 'id_producto', 'id_sucursal', 'fecha', 'cantidad', 'precio_unitario', 'descuento', 'costo_unitario'
$idsHist    = 'id_venta', 'id_detalle', 'id_cliente', 'id_producto', 'id_sucursal'
$reglasHist = @(
    [pscustomobject]@{ Nombre = 'Campo obligatorio vacío'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) foreach ($c in $camposHist) { if (-not (Txt $f.$c)) { return $true } }; $false } }
    [pscustomobject]@{ Nombre = 'Fecha inexistente o con formato inválido'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not (EsFecha $f.fecha) } }
    [pscustomobject]@{ Nombre = 'Cantidad no entera o no positiva'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not (EsEnteroPositivo $f.cantidad) } }
    [pscustomobject]@{ Nombre = 'Descuento fuera del rango 0 a 1'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not (EnRango $f.descuento 0 1) } }
    [pscustomobject]@{ Nombre = 'Precio o costo no positivo'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not (EnRango $f.precio_unitario 0.01 99999999) -or -not (EnRango $f.costo_unitario 0.01 99999999) } }
    [pscustomobject]@{ Nombre = 'Cliente inexistente en Odoo'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not $setCli.Contains((Txt $f.id_cliente)) } }
    [pscustomobject]@{ Nombre = 'Producto inexistente en Odoo'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not $setProd.Contains((Txt $f.id_producto)) } }
    [pscustomobject]@{ Nombre = 'Sucursal inexistente en Odoo'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not $setSuc.Contains((Txt $f.id_sucursal)) } }
    [pscustomobject]@{ Nombre = 'Espacios al inicio o final en identificadores'; Tipo = 'Corrección'; Tratamiento = 'Corregir con TRIM'; Cond = { param($f) foreach ($c in $idsHist) { if ("$($f.$c)" -ne (Txt $f.$c)) { return $true } }; $false } }
)
$camposTend = 'id_tendencia', 'id_producto', 'fecha', 'factor_tendencia'
$reglasTend = @(
    [pscustomobject]@{ Nombre = 'Campo obligatorio vacío'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) foreach ($c in $camposTend) { if (-not (Txt $f.$c)) { return $true } }; $false } }
    [pscustomobject]@{ Nombre = 'Fecha inexistente o con formato inválido'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not (EsFecha $f.fecha) } }
    [pscustomobject]@{ Nombre = 'Factor de tendencia fuera del rango -1 a 1'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not (EnRango $f.factor_tendencia -1 1) } }
    [pscustomobject]@{ Nombre = 'Producto inexistente en Odoo'; Tipo = 'Rechazo'; Tratamiento = 'Rechazar con motivo'; Cond = { param($f) -not $setProd.Contains((Txt $f.id_producto)) } }
    [pscustomobject]@{ Nombre = 'Espacios al inicio o final en identificadores'; Tipo = 'Corrección'; Tratamiento = 'Corregir con TRIM'; Cond = { param($f) ("$($f.id_tendencia)" -ne (Txt $f.id_tendencia)) -or ("$($f.id_producto)" -ne (Txt $f.id_producto)) } }
    [pscustomobject]@{ Nombre = 'Justificación vacía'; Tipo = 'Corrección'; Tratamiento = "Imputar 'SIN JUSTIFICACION'"; Cond = { param($f) -not (Txt $f.justificacion) } }
)

function Anomalias([string]$archivo, $filas, [string]$clave, $reglas) {
    $vistos = NuevoSet @(); $dup = 0
    foreach ($f in $filas) { if (-not $vistos.Add((Txt $f.$clave))) { $dup++ } }
    $exactos = $filas.Count - (NuevoSet ($filas | ForEach-Object { ($_.PSObject.Properties.Value) -join '|' })).Count
    [pscustomobject]@{ Archivo = $archivo; Regla = "Duplicado por $clave ($exactos copias exactas)"; Tipo = 'Duplicado'; Filas = $dup; Tratamiento = 'Eliminar; conservar la primera ocurrencia' }
    foreach ($r in $reglas) {
        [pscustomobject]@{ Archivo = $archivo; Regla = $r.Nombre; Tipo = $r.Tipo; Filas = $filas.Where({ & $r.Cond $_ }).Count; Tratamiento = $r.Tratamiento }
    }
}
function Proyeccion([string]$archivo, $filas, [string]$clave, $reglas) {
    $vistos = NuevoSet @(); $dup = 0; $corr = 0; $rech = 0; $val = 0
    foreach ($f in $filas) {
        if (-not $vistos.Add((Txt $f.$clave))) { $dup++; continue }
        if ($reglas | Where-Object { $_.Tipo -eq 'Rechazo' -and (& $_.Cond $f) } | Select-Object -First 1) { $rech++; continue }
        if ($reglas | Where-Object { $_.Tipo -eq 'Corrección' -and (& $_.Cond $f) } | Select-Object -First 1) { $corr++ }
        $val++
    }
    [pscustomobject]@{ Archivo = $archivo; Extraidos = $filas.Count; Duplicados = $dup; Corregidos = $corr; Rechazados = $rech; Validos = $val }
}
$anomalias  = @(Anomalias 'ventas_historicas.csv' $hist 'id_detalle' $reglasHist) + @(Anomalias 'tendencias.csv' $tend 'id_tendencia' $reglasTend)
$proyeccion = @((Proyeccion 'ventas_historicas.csv' $hist 'id_detalle' $reglasHist), (Proyeccion 'tendencias.csv' $tend 'id_tendencia' $reglasTend))

# 5. Correspondencia de claves contra los maestros de Odoo
$sCli  = SqlLista 'SELECT DISTINCT id_cliente FROM dbo.ventas'
$sSuc  = SqlLista 'SELECT DISTINCT id_sucursal FROM dbo.ventas'
$sProd = SqlLista 'SELECT DISTINCT id_producto FROM dbo.detalle_ventas'
$sVen  = SqlLista 'SELECT id_venta FROM dbo.ventas'
$sDet  = SqlLista 'SELECT id_detalle FROM dbo.detalle_ventas'
function Corr([string]$concepto, [string]$fuente, $valores, $set, [bool]$esCsv) {
    $v = @($valores | ForEach-Object { Txt $_ } | Where-Object { $_ } | Sort-Object -Unique)
    $sin = @($v | Where-Object { -not $set.Contains($_) })
    [pscustomobject]@{
        Concepto = $concepto; Fuente = $fuente; Distintos = $v.Count; SinCorrespondencia = $sin.Count
        Ejemplos = ($sin | Select-Object -First 3) -join ', '
        Estado = $(if ($sin.Count -eq 0) { 'OK' } elseif ($esCsv) { 'Se rechaza en el ETL' } else { 'REVISAR' })
    }
}
$correspondencia = @(
    (Corr 'Cliente' 'SQL Server ventas.id_cliente' $sCli $setCli $false),
    (Corr 'Cliente' 'CSV ventas_historicas.id_cliente' $hist.id_cliente $setCli $true),
    (Corr 'Sucursal' 'SQL Server ventas.id_sucursal' $sSuc $setSuc $false),
    (Corr 'Sucursal' 'CSV ventas_historicas.id_sucursal' $hist.id_sucursal $setSuc $true),
    (Corr 'Producto' 'SQL Server detalle_ventas.id_producto' $sProd $setProd $false),
    (Corr 'Producto' 'CSV ventas_historicas.id_producto (TRIM)' $hist.id_producto $setProd $true),
    (Corr 'Producto' 'CSV tendencias.id_producto (TRIM)' $tend.id_producto $setProd $true)
)

# 6. Identificadores de venta y detalle por sistema de origen
$ids = [ordered]@{
    'Odoo'       = @{ V = @($oVen.id_venta); D = @($oDet.id_detalle) }
    'SQL Server' = @{ V = $sVen; D = $sDet }
    'CSV'        = @{ V = @($hist.id_venta); D = @($hist.id_detalle) }
}
function Prefijos($valores) { (@($valores | ForEach-Object { $t = Txt $_; if ($t.Length -ge 2) { $t.Substring(0, 2) } } | Sort-Object -Unique)) -join ', ' }
$prefijos = foreach ($s in $ids.Keys) {
    [pscustomobject]@{
        Sistema = $s; PrefijoVenta = Prefijos $ids[$s].V; PrefijoDetalle = Prefijos $ids[$s].D
        VentasDistintas = @($ids[$s].V | ForEach-Object { Txt $_ } | Sort-Object -Unique).Count; Lineas = @($ids[$s].D).Count
    }
}
$sistemas = @($ids.Keys)
$colisiones = for ($i = 0; $i -lt $sistemas.Count; $i++) {
    for ($j = $i + 1; $j -lt $sistemas.Count; $j++) {
        $a = $sistemas[$i]; $b = $sistemas[$j]
        $setV = NuevoSet ($ids[$a].V | ForEach-Object { Txt $_ }); $setD = NuevoSet ($ids[$a].D | ForEach-Object { Txt $_ })
        [pscustomobject]@{
            Sistemas = "$a / $b"
            IdVentaCompartidos = @($ids[$b].V | ForEach-Object { Txt $_ } | Where-Object { $setV.Contains($_) } | Sort-Object -Unique).Count
            IdDetalleCompartidos = @($ids[$b].D | ForEach-Object { Txt $_ } | Where-Object { $setD.Contains($_) } | Sort-Object -Unique).Count
        }
    }
}

# 7. Consistencia de precio y costo con el catálogo de Odoo
function ComparaPrecios([string]$fuente, $filas) {
    $eval = 0; $difP = 0; $difC = 0
    foreach ($x in $filas) {
        if (-not $precio.ContainsKey($x.Producto)) { continue }
        $eval += $x.Peso
        if ($x.Precio -ne $precio[$x.Producto]) { $difP += $x.Peso }
        if ($x.Costo -ne $costo[$x.Producto]) { $difC += $x.Peso }
    }
    [pscustomobject]@{ Fuente = $fuente; LineasEvaluadas = $eval; PrecioDistinto = $difP; CostoDistinto = $difC; Estado = $(if ($difP + $difC -eq 0) { 'OK' } else { 'REVISAR' }) }
}
$pOdoo = $oDet | ForEach-Object { [pscustomobject]@{ Producto = $_.id_producto; Precio = [math]::Round([decimal]$_.precio_unitario, 2); Costo = [math]::Round([decimal]$_.costo_unitario, 2); Peso = 1 } }
$pSql = SqlLista 'SELECT CONCAT(id_producto, ''|'', precio_unitario, ''|'', costo_unitario, ''|'', COUNT(*)) FROM dbo.detalle_ventas GROUP BY id_producto, precio_unitario, costo_unitario' | ForEach-Object {
    $c = $_.Split('|'); [pscustomobject]@{ Producto = $c[0]; Precio = (Num $c[1]); Costo = (Num $c[2]); Peso = [int]$c[3] }
}
$pCsv = $hist | Where-Object { (EnRango $_.precio_unitario 0 99999999) -and (EnRango $_.costo_unitario 0 99999999) } | ForEach-Object {
    [pscustomobject]@{ Producto = (Txt $_.id_producto); Precio = (Num $_.precio_unitario); Costo = (Num $_.costo_unitario); Peso = 1 }
}
$precios = @((ComparaPrecios 'Odoo detalles' $pOdoo), (ComparaPrecios 'SQL Server detalle_ventas' $pSql), (ComparaPrecios 'CSV ventas_historicas' $pCsv))

# 8. Evidencia
$ok = -not (@($correspondencia | Where-Object { $_.Estado -eq 'REVISAR' }) + @($precios | Where-Object { $_.Estado -ne 'OK' }))
$w = 220
$txt = @(
    "=== PERFIL DE FUENTES Y CORRESPONDENCIA - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===",
    "Odoo $($odoo.Version) en $($odoo.Base) | SQL Server $($cfg['SQL_SERVER'])/$dbOp",
    '', '--- ENCABEZADOS CSV ---'
) + @($encabezados.GetEnumerator() | ForEach-Object { "$($_.Key): $($_.Value)" }) + @(
    '', '--- PERFIL POR COLUMNA ---', ($perfil | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- ANOMALIAS DETECTADAS (sobre todas las filas) ---', ($anomalias | Format-Table Archivo, Regla, Tipo, Filas, Tratamiento -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PROYECCION DE CALIDAD (duplicados primero, luego reglas) ---', ($proyeccion | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- CORRESPONDENCIA CON MAESTROS DE ODOO ---', ($correspondencia | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- IDENTIFICADORES POR SISTEMA ---', ($prefijos | Format-Table -AutoSize | Out-String -Width $w).Trim(), ($colisiones | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', '--- PRECIO Y COSTO VS CATALOGO ---', ($precios | Format-Table -AutoSize | Out-String -Width $w).Trim(),
    '', "RESULTADO: $(if ($ok) { 'TODO OK' } else { 'HAY FALLAS' })"
)
($txt -join "`n") | Set-Content -LiteralPath (Join-Path $evDir 'perfil_fuentes.txt') -Encoding utf8NoBOM
Write-Host ($txt -join "`n")

[pscustomobject]@{
    Ok = $ok; Encabezados = $encabezados; Perfil = $perfil; Anomalias = $anomalias; Proyeccion = $proyeccion
    Correspondencia = $correspondencia; Prefijos = $prefijos; Colisiones = $colisiones; Precios = $precios
}
if (-not $ok) { exit 1 }
