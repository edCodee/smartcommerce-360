#requires -Version 7
<#
  Fase 7 - Genera el proyecto de Power BI SC360_Dashboard (PBIP) con modelo TMDL y reporte PBIR,
  en el formato de Power BI Desktop 2.160 (compatibilityLevel 1606, PBIR 4.0, visualContainer 2.15.0).
  Modelo: vistas bi del DW (parámetros Servidor y BaseDatos), relaciones, tabla de fechas y medidas.
  Reporte: indicadores, evolución mensual, ranking de productos, sucursales, categorías, clientes y filtros.
  Después: abrir powerbi/SC360_Dashboard.pbip, Actualizar y Guardar como powerbi/SC360_Dashboard.pbix.
  Uso: pwsh scripts/powerbi/generar_pbip.ps1 [-Forzar]
#>
param([switch]$Forzar)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. (Join-Path $raiz 'scripts\_comun.ps1')
$cfg    = Get-Sc360Config
$db     = $cfg['SQL_DB_DW']
$srv    = $cfg['SQL_SERVER']
$dirPbi = Join-Path $raiz 'powerbi'
$nombre = 'SC360_Dashboard'
$dirRep = Join-Path $dirPbi "$nombre.Report"
$dirSem = Join-Path $dirPbi "$nombre.SemanticModel"
$tema   = Join-Path $dirPbi 'recursos\Fluent2-CY26SU11.json'
if (-not (Test-Path -LiteralPath $tema)) { throw "Falta el tema base $tema" }
if ((Test-Path -LiteralPath $dirRep) -or (Test-Path -LiteralPath $dirSem)) {
    if (-not $Forzar) { throw 'El proyecto ya existe. Usar -Forzar para regenerarlo (se pierden los cambios hechos en Power BI Desktop).' }
    Remove-Item -LiteralPath $dirRep, $dirSem -Recurse -Force -ErrorAction SilentlyContinue
}
function G { [guid]::NewGuid().ToString() }
function Archivo([string]$ruta, $contenido) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $ruta) -Force | Out-Null
    Set-Content -LiteralPath $ruta -Value $contenido -Encoding utf8NoBOM
}
function Json($o) { $o | ConvertTo-Json -Depth 60 }
function NombreTmdl([string]$n) { if ($n -match '^[A-Za-z_][A-Za-z0-9_]*$') { $n } else { "'" + $n.Replace("'", "''") + "'" } }
$tab = "`t"

# ---------------------------------------------------------------- Proyecto
Archivo (Join-Path $dirPbi "$nombre.pbip") (Json ([ordered]@{ version = '1.0'; artifacts = @(@{ report = @{ path = "$nombre.Report" } }); settings = @{ enableAutoRecovery = $true } }))
foreach ($p in @(@($dirRep, 'Report'), @($dirSem, 'SemanticModel'))) {
    Archivo (Join-Path $p[0] '.platform') (Json ([ordered]@{
        '$schema' = 'https://developer.microsoft.com/json-schemas/fabric/gitIntegration/platformProperties/2.0.0/schema.json'
        metadata  = [ordered]@{ type = $p[1]; displayName = $nombre }
        config    = [ordered]@{ version = '2.0'; logicalId = (G) }
    }))
}

# ---------------------------------------------------------------- Modelo semántico (TMDL)
$def = Join-Path $dirSem 'definition'
Archivo (Join-Path $dirSem 'definition.pbism') (Json ([ordered]@{ version = '4.2'; settings = @{} }))
Archivo (Join-Path $def 'database.tmdl') "database`n${tab}compatibilityLevel: 1606`n"
Archivo (Join-Path $def 'cultures\es-EC.tmdl') "cultureInfo es-EC`n"
$tablas = 'Fecha', 'Cliente', 'Producto', 'Sucursal', 'Ventas', 'Tendencias', 'Inventario'
$ordenConsultas = (@('Servidor', 'BaseDatos') + $tablas | ForEach-Object { '"' + $_ + '"' }) -join ','
Archivo (Join-Path $def 'model.tmdl') (@(
    'model Model', "${tab}culture: es-EC", "${tab}defaultPowerBIDataSourceVersion: powerBI_V3", "${tab}sourceQueryCulture: es-EC",
    "${tab}dataAccessOptions", "${tab}${tab}legacyRedirects", "${tab}${tab}returnErrorValuesAsNull", '',
    'annotation __PBI_TimeIntelligenceEnabled = 0', '',
    "annotation PBI_QueryOrder = [$ordenConsultas]", '',
    'ref table Medidas'
) + ($tablas | ForEach-Object { "ref table $_" }) + @('', 'ref cultureInfo es-EC', '') -join "`n")

Archivo (Join-Path $def 'expressions.tmdl') (@(
    "expression Servidor = ""$srv"" meta [IsParameterQuery=true, Type=""Text"", IsParameterQueryRequired=true]", "${tab}lineageTag: $(G)", '', "${tab}annotation PBI_ResultType = Text", '',
    "expression BaseDatos = ""$db"" meta [IsParameterQuery=true, Type=""Text"", IsParameterQueryRequired=true]", "${tab}lineageTag: $(G)", '', "${tab}annotation PBI_ResultType = Text", ''
) -join "`n")

$cols = @(Get-Sc360SqlTabla -Base $db -Consulta "SELECT TABLE_NAME AS Tabla, COLUMN_NAME AS Columna, DATA_TYPE AS Tipo FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = 'bi' ORDER BY TABLE_NAME, ORDINAL_POSITION")
function TipoTmdl([string]$t) { switch -regex ($t) { '^(int|bigint|smallint|tinyint)$' { 'int64' } '^(decimal|numeric|float|real|money)$' { 'double' } '^(date|datetime|datetime2|smalldatetime)$' { 'dateTime' } '^bit$' { 'boolean' } default { 'string' } } }
$monedas     = 'TotalBruto', 'TotalNeto', 'CostoTotal', 'MargenComercial', 'PrecioUnitario', 'CostoUnitario', 'PrecioLista', 'CostoLista'
$porcentajes = 'Descuento', 'FactorTendencia'
$ordenPor    = @{ 'Fecha.Mes' = 'MesNumero'; 'Fecha.MesCorto' = 'MesNumero'; 'Fecha.EtiquetaMes' = 'AñoMes'; 'Fecha.DiaSemana' = 'DiaSemanaNumero' }
$hechos      = 'Ventas', 'Tendencias', 'Inventario'

foreach ($t in $tablas) {
    $c = @($cols | Where-Object Tabla -eq $t)
    if (-not $c) { throw "La vista bi.$t no tiene columnas (ejecutar sql/dw/11_vistas_bi.sql)" }
    $l = [System.Collections.Generic.List[string]]::new()
    $l.Add("table $t"); $l.Add("${tab}lineageTag: $(G)")
    if ($t -eq 'Fecha') { $l.Add("${tab}dataCategory: Time") }
    $l.Add('')
    foreach ($col in $c) {
        $n = $col.Columna; $tipo = TipoTmdl $col.Tipo
        $l.Add("${tab}column $(NombreTmdl $n)")
        $l.Add("${tab}${tab}dataType: $tipo")
        if ($t -eq 'Fecha' -and $n -eq 'Fecha') { $l.Add("${tab}${tab}isKey") }
        if ($n -like 'sk_*') { $l.Add("${tab}${tab}isHidden") }
        $fmt = if ($tipo -eq 'dateTime') { 'dd/mm/yyyy' } elseif ($monedas -contains $n) { '\$#,0.00' } elseif ($porcentajes -contains $n) { '0.00%' } elseif ($tipo -eq 'int64' -and $n -notlike 'sk_*' -and $n -ne 'Año') { '#,0' } elseif ($n -eq 'Año') { '0' } else { $null }
        if ($fmt) { $l.Add("${tab}${tab}formatString: $fmt") }
        $l.Add("${tab}${tab}lineageTag: $(G)")
        $suma = ($hechos -contains $t) -and ($tipo -in 'int64', 'double') -and ($n -notlike 'sk_*')
        $l.Add("${tab}${tab}summarizeBy: $(if ($suma) { 'sum' } else { 'none' })")
        $l.Add("${tab}${tab}sourceColumn: $n")
        $clave = "$t.$n"
        if ($ordenPor.ContainsKey($clave)) { $l.Add("${tab}${tab}sortByColumn: $(NombreTmdl $ordenPor[$clave])") }
        $l.Add(''); $l.Add("${tab}${tab}annotation SummarizationSetBy = Automatic"); $l.Add('')
    }
    $l.Add("${tab}partition $t = m")
    $l.Add("${tab}${tab}mode: import")
    $l.Add("${tab}${tab}source =")
    $l.Add("${tab}${tab}${tab}${tab}let")
    $l.Add("${tab}${tab}${tab}${tab}    Origen = Sql.Database(Servidor, BaseDatos),")
    $l.Add("${tab}${tab}${tab}${tab}    Datos = Origen{[Schema=""bi"",Item=""$t""]}[Data]")
    $l.Add("${tab}${tab}${tab}${tab}in")
    $l.Add("${tab}${tab}${tab}${tab}    Datos")
    $l.Add(''); $l.Add("${tab}annotation PBI_ResultType = Table"); $l.Add('')
    Archivo (Join-Path $def "tables\$t.tmdl") ($l -join "`n")
}

# Tabla de medidas
$medidas = @(
    ,@('Ingresos Netos',               'SUM ( Ventas[TotalNeto] )',                                      '\$#,0.00', 'Indicadores')
    ,@('Unidades Vendidas',            'SUM ( Ventas[Cantidad] )',                                       '#,0',      'Indicadores')
    ,@('Clientes con Compras',         'DISTINCTCOUNT ( Ventas[sk_cliente] )',                           '#,0',      'Indicadores')
    ,@('Margen Comercial',             'SUM ( Ventas[MargenComercial] )',                                '\$#,0.00', 'Indicadores')
    ,@('Cantidad de Ventas',           'DISTINCTCOUNT ( Ventas[IdVenta] )',                              '#,0',      'Indicadores')
    ,@('Total Bruto',                  'SUM ( Ventas[TotalBruto] )',                                     '\$#,0.00', 'Complementarias')
    ,@('Descuentos',                   '[Total Bruto] - [Ingresos Netos]',                               '\$#,0.00', 'Complementarias')
    ,@('Margen %',                     'DIVIDE ( [Margen Comercial], [Ingresos Netos] )',                '0.00%',    'Complementarias')
    ,@('Ticket Promedio',              'DIVIDE ( [Ingresos Netos], [Cantidad de Ventas] )',              '\$#,0.00', 'Complementarias')
    ,@('Ingresos por Cliente',         'DIVIDE ( [Ingresos Netos], [Clientes con Compras] )',            '\$#,0.00', 'Clientes')
    ,@('Compras por Cliente',          'DIVIDE ( [Cantidad de Ventas], [Clientes con Compras] )',        '#,0.00',   'Clientes')
    ,@('Ingresos Mes Anterior',        'CALCULATE ( [Ingresos Netos], DATEADD ( Fecha[Fecha], -1, MONTH ) )', '\$#,0.00', 'Tiempo')
    ,@('Variación Mensual %',          'DIVIDE ( [Ingresos Netos] - [Ingresos Mes Anterior], [Ingresos Mes Anterior] )', '0.00%', 'Tiempo')
    ,@('Stock Total',                  'SUM ( Inventario[Stock] )',                                      '#,0',      'Inventario y tendencias')
    ,@('Factor de Tendencia Promedio', 'AVERAGE ( Tendencias[FactorTendencia] )',                        '0.00%',    'Inventario y tendencias')
)
$l = [System.Collections.Generic.List[string]]::new()
$l.Add('table Medidas'); $l.Add("${tab}lineageTag: $(G)"); $l.Add('')
foreach ($m in $medidas) {
    $l.Add("${tab}measure $(NombreTmdl $m[0]) = $($m[1])")
    $l.Add("${tab}${tab}formatString: $($m[2])")
    $l.Add("${tab}${tab}displayFolder: $($m[3])")
    $l.Add("${tab}${tab}lineageTag: $(G)"); $l.Add('')
}
$l.Add("${tab}measure 'Ingresos Top 10 Productos' =")
$l.Add("${tab}${tab}${tab}VAR _Posicion = RANKX ( ALLSELECTED ( Producto[Producto] ), [Ingresos Netos], , DESC, DENSE )")
$l.Add("${tab}${tab}${tab}RETURN IF ( NOT ISBLANK ( [Ingresos Netos] ) && _Posicion <= 10, [Ingresos Netos] )")
$l.Add("${tab}${tab}formatString: \$#,0.00"); $l.Add("${tab}${tab}displayFolder: Ranking"); $l.Add("${tab}${tab}lineageTag: $(G)"); $l.Add('')
$l.Add("${tab}column Columna"); $l.Add("${tab}${tab}isHidden"); $l.Add("${tab}${tab}lineageTag: $(G)"); $l.Add("${tab}${tab}isNameInferred"); $l.Add("${tab}${tab}sourceColumn: [Columna]"); $l.Add('')
$l.Add("${tab}partition Medidas = calculated"); $l.Add("${tab}${tab}source = ROW ( ""Columna"", ""OK"" )"); $l.Add('')
Archivo (Join-Path $def 'tables\Medidas.tmdl') ($l -join "`n")

# Relaciones (muchos a uno, dirección simple)
$rel = @(
    @('Ventas.sk_fecha', 'Fecha.sk_fecha'), @('Ventas.sk_cliente', 'Cliente.sk_cliente'), @('Ventas.sk_producto', 'Producto.sk_producto'), @('Ventas.sk_sucursal', 'Sucursal.sk_sucursal'),
    @('Tendencias.sk_producto', 'Producto.sk_producto'), @('Tendencias.sk_fecha', 'Fecha.sk_fecha'),
    @('Inventario.sk_producto', 'Producto.sk_producto'), @('Inventario.sk_sucursal', 'Sucursal.sk_sucursal')
)
Archivo (Join-Path $def 'relationships.tmdl') (($rel | ForEach-Object { "relationship $(G)`n${tab}fromColumn: $($_[0])`n${tab}toColumn: $($_[1])`n" }) -join "`n")

# ---------------------------------------------------------------- Reporte (PBIR)
$defR = Join-Path $dirRep 'definition'
Archivo (Join-Path $dirRep 'definition.pbir') (Json ([ordered]@{ version = '4.0'; datasetReference = @{ byPath = @{ path = "../$nombre.SemanticModel" } } }))
Archivo (Join-Path $defR 'version.json') (Json ([ordered]@{ '$schema' = 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/versionMetadata/1.0.0/schema.json'; version = '2.0.0' }))
Copy-Item -LiteralPath $tema -Destination (New-Item -ItemType Directory -Path (Join-Path $dirRep 'StaticResources\SharedResources\BaseThemes') -Force).FullName
function Lit([string]$v) { @{ expr = @{ Literal = @{ Value = $v } } } }
Archivo (Join-Path $defR 'report.json') (Json ([ordered]@{
    '$schema' = 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/report/3.4.0/schema.json'
    themeCollection = @{ baseTheme = [ordered]@{ name = 'Fluent2-CY26SU11'; reportVersionAtImport = [ordered]@{ visual = '2.15.0'; report = '3.4.0'; page = '2.3.1' }; type = 'SharedResources' } }
    objects = @{ section = @(@{ properties = @{ verticalAlignment = (Lit "'Top'") } }) }
    resourcePackages = @(@{ name = 'SharedResources'; type = 'SharedResources'; items = @(@{ name = 'Fluent2-CY26SU11'; path = 'BaseThemes/Fluent2-CY26SU11.json'; type = 'BaseTheme' }) })
    settings = [ordered]@{ useStylableVisualContainerHeader = $true; exportDataMode = 'AllowSummarized'; defaultDrillFilterOtherVisuals = $true; allowChangeFilterTypes = $true; useEnhancedTooltips = $true; useDefaultAggregateDisplayName = $true }
}))
$pagina = 'resumenComercial'
$dirPagina = Join-Path $defR "pages\$pagina"
Archivo (Join-Path $defR 'pages\pages.json') (Json ([ordered]@{ '$schema' = 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/pagesMetadata/1.1.0/schema.json'; pageOrder = @($pagina); activePageName = $pagina }))
Archivo (Join-Path $dirPagina 'page.json') (Json ([ordered]@{ '$schema' = 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/page/2.1.0/schema.json'; name = $pagina; displayName = 'Resumen comercial'; displayOption = 'FitToPage'; height = 1080; width = 1920 }))

function Med([string]$m) { @{ Measure = @{ Expression = @{ SourceRef = @{ Entity = 'Medidas' } }; Property = $m } } }
function Col([string]$t, [string]$c) { @{ Column = @{ Expression = @{ SourceRef = @{ Entity = $t } }; Property = $c } } }
function PM([string]$m) { [ordered]@{ field = (Med $m); queryRef = "Medidas.$m"; nativeQueryRef = $m } }
function PC([string]$t, [string]$c, [switch]$Activa) { $p = [ordered]@{ field = (Col $t $c); queryRef = "$t.$c"; nativeQueryRef = $c }; if ($Activa) { $p.active = $true }; $p }
function OrdenDesc([string]$m) { [ordered]@{ sort = @([ordered]@{ field = (Med $m); direction = 'Descending' }); isDefaultSort = $false } }
$script:z = 0
function Visual([string]$id, [string]$tipo, [double]$x, [double]$y, [double]$w, [double]$h, $estado, [string]$titulo, $objetos = $null, $orden = $null) {
    $script:z += 1000
    $q = [ordered]@{ queryState = $estado }
    if ($orden) { $q.sortDefinition = $orden }
    $v = [ordered]@{ visualType = $tipo; query = $q }
    if ($objetos) { $v.objects = $objetos }
    $v.visualContainerObjects = @{ title = @(@{ properties = [ordered]@{ show = (Lit 'true'); text = (Lit "'$titulo'") } }) }
    $v.drillFilterOtherVisuals = $true
    Archivo (Join-Path $dirPagina "visuals\$id\visual.json") (Json ([ordered]@{
        '$schema' = 'https://developer.microsoft.com/json-schemas/fabric/item/report/definition/visualContainer/2.15.0/schema.json'
        name = $id
        position = [ordered]@{ x = $x; y = $y; z = $script:z; height = $h; width = $w; tabOrder = $script:z }
        visual = $v
    }))
}

# Fila 1: indicadores
$kpis = @(@('kpiIngresos', 'Ingresos Netos'), @('kpiUnidades', 'Unidades Vendidas'), @('kpiClientes', 'Clientes con Compras'), @('kpiMargen', 'Margen Comercial'), @('kpiVentas', 'Cantidad de Ventas'))
for ($i = 0; $i -lt $kpis.Count; $i++) {
    Visual $kpis[$i][0] 'cardVisual' (20 + $i * 376) 20 360 120 @{ Data = @{ projections = @((PM $kpis[$i][1])) } } $kpis[$i][1]
}
# Fila 2: filtros
Visual 'filtroFecha' 'slicer' 20 160 620 90 @{ Values = @{ projections = @((PC 'Fecha' 'Fecha' -Activa)) } } 'Rango de fechas' @{ data = @(@{ properties = @{ mode = (Lit "'Between'") } }) }
Visual 'filtroSucursal' 'slicer' 660 160 400 90 @{ Values = @{ projections = @((PC 'Sucursal' 'Sucursal' -Activa)) } } 'Sucursal' @{ data = @(@{ properties = @{ mode = (Lit "'Dropdown'") } }) }
Visual 'filtroCategoria' 'slicer' 1080 160 400 90 @{ Values = @{ projections = @((PC 'Producto' 'Categoria' -Activa)) } } 'Categoría' @{ data = @(@{ properties = @{ mode = (Lit "'Dropdown'") } }) }
# Fila 3: evolución mensual y categorías
Visual 'evolucionMensual' 'lineChart' 20 270 1180 380 @{ Category = @{ projections = @((PC 'Fecha' 'EtiquetaMes' -Activa)) }; Y = @{ projections = @((PM 'Ingresos Netos'), (PM 'Margen Comercial')) } } 'Evolución mensual de ventas'
Visual 'ingresosCategoria' 'donutChart' 1220 270 680 380 @{ Category = @{ projections = @((PC 'Producto' 'Categoria' -Activa)) }; Y = @{ projections = @((PM 'Ingresos Netos')) } } 'Distribución de ingresos por categoría'
# Fila 4: ranking, sucursales y clientes
Visual 'rankingProductos' 'clusteredBarChart' 20 670 620 390 @{ Category = @{ projections = @((PC 'Producto' 'Producto' -Activa)) }; Y = @{ projections = @((PM 'Ingresos Top 10 Productos')) } } 'Top 10 productos por ingresos' $null (OrdenDesc 'Ingresos Top 10 Productos')
Visual 'rendimientoSucursal' 'clusteredColumnChart' 660 670 560 390 @{ Category = @{ projections = @((PC 'Sucursal' 'Sucursal' -Activa)) }; Y = @{ projections = @((PM 'Ingresos Netos'), (PM 'Margen Comercial')) } } 'Rendimiento comercial por sucursal'
Visual 'comportamientoClientes' 'tableEx' 1240 670 660 390 @{ Values = @{ projections = @((PC 'Cliente' 'Cliente'), (PC 'Cliente' 'Ciudad'), (PC 'Cliente' 'RangoEdad'), (PM 'Cantidad de Ventas'), (PM 'Ingresos Netos'), (PM 'Ticket Promedio')) } } 'Comportamiento comercial de clientes' $null (OrdenDesc 'Ingresos Netos')

$n = @(Get-ChildItem -LiteralPath $dirPagina -Recurse -Filter 'visual.json').Count
Write-Output "PBIP_OK|$(Join-Path $dirPbi "$nombre.pbip")|tablas: $($tablas.Count + 1)|medidas: $($medidas.Count + 1)|relaciones: $($rel.Count)|visuales: $n"
