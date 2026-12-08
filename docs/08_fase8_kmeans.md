# Fase 8 - Segmentación de clientes con K-Means

Fecha de verificación: 2026-12-08 03:36

## Objetivo

Identificar patrones de comportamiento comercial mediante aprendizaje no supervisado (K-Means), con datos extraídos directamente del Data Warehouse, y almacenar la segmentación para su consulta mediante la API REST.

## Preparación de datos

- Fuente: dw.Fact_Ventas y dw.Dim_Cliente (consulta directa al DW, autenticación de Windows, parámetros desde .env).
- Un registro por cliente con compras válidas: 500 clientes.
- Atributos: id_cliente, nombre, edad, gasto total (suma de total_neto) y frecuencia de compra.
- Frecuencia = ventas distintas identificadas por sistema de origen + id de venta (no cantidad de líneas de detalle).
- Variables del modelo: edad, gasto total y frecuencia, estandarizadas con StandardScaler (z-score) para que ninguna domine por su escala.

| Variable    | Media       | Desviacion  |     | --- | --- | --- |
| edad        | 50.9000     | 17.9917     |     |     |     |     |
| gasto_total | 78,493.9178 | 20,130.6824 |     |     |     |     |
| frecuencia  | 19.3000     | 3.9459      |     |     |     |     |

## Entrenamiento

| Parámetro                 | Valor                          |
| ------------------------- | ------------------------------ |
| Algoritmo                 | KMeans (scikit-learn)          |
| Clústeres (k)             | 3                              |
| Semilla (random_state)    | 3602026 (semilla del proyecto) |
| Inicializaciones (n_init) | 10                             |
| Silhouette                | 0.3094                         |
| Inercia                   | 691.83                         |

Los clústeres se numeran de menor a mayor gasto promedio, de modo que la numeración no depende del orden interno del algoritmo. El modelo se entrenó dos veces y ningún cliente cambió de clúster (reproducibilidad).

Evaluación de k como referencia (el enunciado fija k = 3):

| k   | Inercia | Silhouette |     | --- | --- | --- |
| 2   | 911.51  | 0.3316     |     |     |     |     |
| 3   | 691.83  | 0.3094     |     |     |     |     |
| 4   | 541.19  | 0.3024     |     |     |     |     |
| 5   | 454.36  | 0.2940     |     |     |     |     |
| 6   | 402.98  | 0.2641     |     |     |     |     |
| 7   | 362.38  | 0.2824     |     |     |     |     |
| 8   | 325.37  | 0.2753     |     |     |     |     |

![Evaluación de k](../evidencias/fase8/kmeans_evaluacion_k.png)

## Resultados por clúster

| Cluster | Segmento             | Clientes | PctClientes | GastoPromedio | FrecuenciaPromedio | EdadPromedio | TicketPromedio | PctIngresos | CategoriaPrincipal |     | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1       | Bajo valor - jóvenes | 132      | 26.40 %     | 63,132.26     | 16.65              | 33.2         | 3,791.38       | 21.23 %     | Deportes           |     |     |     |     |     |     |     |     |     |     |     |
| 2       | Bajo valor - mayores | 161      | 32.20 %     | 67,086.28     | 17.16              | 66.2         | 3,910.53       | 27.52 %     | Deportes           |     |     |     |     |     |     |     |     |     |     |     |
| 3       | Alto valor           | 207      | 41.40 %     | 97,162.36     | 22.66              | 50.3         | 4,288.40       | 51.25 %     | Deportes           |     |     |     |     |     |     |     |     |     |     |     |

Centros de los clústeres (escala original y estandarizada):

| Cluster | Edad  | Gasto     | Frecuencia | Z_Edad | Z_Gasto | Z_Frecuencia |     | --- | --- | --- | --- | --- | --- | --- |
| 1       | 33.21 | 63,132.26 | 16.65      | -0.983 | -0.763  | -0.671       |     |     |     |     |     |     |     |     |
| 2       | 66.23 | 67,086.28 | 17.16      | 0.852  | -0.567  | -0.544       |     |     |     |     |     |     |     |     |
| 3       | 50.26 | 97,162.36 | 22.66      | -0.036 | 0.927   | 0.851        |     |     |     |     |     |     |     |     |

![Frecuencia vs gasto](../evidencias/fase8/kmeans_frecuencia_gasto.png)

![Edad vs gasto](../evidencias/fase8/kmeans_edad_gasto.png)

![Perfiles](../evidencias/fase8/kmeans_perfiles.png)

## Interpretación y utilidad comercial

El Silhouette de 0.3094 indica una estructura de grupos razonable, con separación moderada entre segmentos. Los segmentos se nombran a partir de sus centros estandarizados: el nivel de valor según el gasto (alto si z > 0.5, bajo si z < -0.5) y, cuando la edad se aparta claramente del promedio, el grupo etario.

- **Clúster 1 - Bajo valor - jóvenes:** 132 clientes (26.4 %) con gasto promedio de $63,132.26, 16.6 compras en promedio, ticket de $3,791.38 y 33.2 años de edad promedio; generan el 21.2 % de los ingresos. Categoría principal: Deportes. *Uso comercial:* Activación: promociones de entrada, cupones por segunda compra y campañas de reactivación de bajo costo. Priorizar canales digitales y mensajes orientados a un público joven.
- **Clúster 2 - Bajo valor - mayores:** 161 clientes (32.2 %) con gasto promedio de $67,086.28, 17.2 compras en promedio, ticket de $3,910.53 y 66.2 años de edad promedio; generan el 27.5 % de los ingresos. Categoría principal: Deportes. *Uso comercial:* Activación: promociones de entrada, cupones por segunda compra y campañas de reactivación de bajo costo. Priorizar atención personalizada y canales tradicionales.
- **Clúster 3 - Alto valor:** 207 clientes (41.4 %) con gasto promedio de $97,162.36, 22.7 compras en promedio, ticket de $4,288.40 y 50.3 años de edad promedio; generan el 51.2 % de los ingresos. Categoría principal: Deportes. *Uso comercial:* Fidelización y retención: beneficios exclusivos, preventas y atención preferente para proteger su gasto.

Utilidad: la segmentación permite asignar presupuesto de marketing según el valor de cada grupo, personalizar campañas por segmento y medir su evolución en cada nueva carga del DW (cada entrenamiento queda registrado en ml.Modelo_Ejecucion).

## Almacenamiento para la API REST

| Objeto                                                                    | Contenido                                                            |
| ------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| ml.Modelo_Ejecucion                                                       | Cada entrenamiento: parámetros, Silhouette, inercia y modelo vigente |
| ml.Resumen_Cluster                                                        | Perfil, centros, interpretación y recomendación por clúster          |
| ml.Segmentacion_Cliente                                                   | Cliente, variables, clúster, segmento y distancia al centro          |
| ml.vw_modelo_vigente, ml.vw_clusters_vigentes, ml.vw_segmentacion_vigente | Vistas del modelo vigente que consumirá la API                       |

Archivos: ml/resultados (segmentacion_clientes.csv, resumen_clusters.csv, evaluacion_k.csv, resultado.json y gráficos).

## Verificación

| Prueba                                                                    | Esperado | Obtenido | Estado |     | --- | --- | --- | --- |
| Un registro por cliente con compras válidas                               | 500      | 500      | OK     |     |     |     |     |     |
| Clústeres del modelo (k = 3)                                              | 3        | 3        | OK     |     |     |     |     |     |
| Suma de clientes por clúster = clientes segmentados                       | 500      | 500      | OK     |     |     |     |     |     |
| Frecuencia = ventas distintas (sistema + id venta) del DW                 | 9650     | 9650     | OK     |     |     |     |     |     |
| Gasto total = ingresos netos del DW (redondeo)                            | SI       | SI       | OK     |     |     |     |     |     |
| Un único modelo vigente                                                   | 1        | 1        | OK     |     |     |     |     |     |
| Silhouette guardado = calculado                                           | 0.309444 | 0.309444 | OK     |     |     |     |     |     |
| Silhouette en el rango válido (-1 a 1)                                    | SI       | SI       | OK     |     |     |     |     |     |
| Todos los clústeres tienen clientes                                       | SI       | SI       | OK     |     |     |     |     |     |
| Reproducibilidad: clientes que cambian de clúster entre los modelos 1 y 2 | 0        | 0        | OK     |     |     |     |     |     |
| Mismo Silhouette en ambos entrenamientos                                  | 0.309444 | 0.309444 | OK     |     |     |     |     |     |

## Reproducción

- pwsh scripts/12_kmeans.ps1 (crea ml/.venv con Python 3.13, instala ml/requirements.txt, crea el esquema ml y entrena)
- Entorno: Python 3.13.15 | pandas 3.1.2 | scikit-learn 1.9.1 | numpy 2.5.5 | matplotlib 3.11.2 | pyodbc 5.5.0 (versiones exactas en ml/requirements-lock.txt)
- Código: ml/segmentacion_kmeans.py

## Criterios de cierre

- [x] Datos extraídos directamente del DW: un registro por cliente con compras válidas
- [x] Identificador, nombre, edad, gasto total y frecuencia (ventas distintas con sistema de origen)
- [x] Variables numéricas seleccionadas y estandarizadas
- [x] K-Means con 3 clústeres y semilla reproducible; cada cliente con su clúster
- [x] Clientes, gasto, frecuencia y edad promedio por clúster; centros; Silhouette; gráficos
- [x] Perfiles interpretados con su utilidad comercial
- [x] Segmentación almacenada en el DW para la API REST
