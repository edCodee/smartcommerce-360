# Fase 1 - Odoo 16, módulo SmartCommerce 360 y servicios de extracción

Fecha de verificación: 2026-12-07 16:21

## Objetivo

Instalar y configurar Odoo 16 con el módulo SmartCommerce 360 V4, generar los datos con la configuración común (semilla 3602026), verificar los registros, identificar las estructuras comerciales y comprobar los servicios de extracción que consumirá KNIME.

## Decisión técnica: Odoo 16 en Docker Compose

El enunciado exige Odoo 16 instalado y disponible en el equipo de evaluación, con PostgreSQL únicamente como motor interno de Odoo, pero no prescribe la forma de instalación. Se eligió Docker Compose frente a una máquina virtual:

| Criterio                                  | Docker Compose (elegido)                 | Máquina virtual                                             |
| ----------------------------------------- | ---------------------------------------- | ----------------------------------------------------------- |
| Replicación desde cero                    | Un script versionado en el repositorio   | Imagen de VM fuera del control de versiones                 |
| Disponibilidad en el equipo de evaluación | Mismo host que KNIME, SSIS y SQL Server  | Depende de que la VM esté encendida y con red               |
| Red                                       | 127.0.0.1:8069 directo                   | Requiere modo bridge o reenvío de puertos                   |
| Recursos                                  | Contenedores livianos                    | Memoria y CPU reservadas para un sistema operativo completo |
| PostgreSQL                                | Sin puertos publicados: solo Odoo lo usa | Accesible en la red de la VM                                |
| Versiones                                 | Imágenes registradas por digest          | Configuración manual                                        |

Configuración (odoo/docker-compose.yml):

- odoo:16.0 (contenedor sc360-odoo), publicado solo en 127.0.0.1:8069.
- postgres:15 (contenedor sc360-db), sin puertos publicados; motor interno exclusivo de Odoo.
- Módulo montado en solo lectura desde fuentes/modulo_odoo en /mnt/extra-addons.
- Base smartcommerce, creada sin datos de demostración y fijada con --db-filter.
- Credenciales en .env (no versionado), generadas por scripts/00_preparar_entorno.ps1.

Versión reportada por el servidor: 16.0-20250909

Imágenes utilizadas:

- odoo:16.0  odoo@sha256:0f36a5002a200bb1649771c2cb9403ca5392d7ac4bb23f9ad500b339df3f5a3a  creada 2025-09-09T13:16:03Z
- postgres:15  postgres@sha256:868b5ee219026c0f34c99d696d4494ccb3705cf1a18bed1e0b9de64d9c011ccd  creada 2026-11-24T04:31:17.84987266Z

## Procedimiento reproducible

1. pwsh scripts/00_preparar_entorno.ps1
2. pwsh scripts/01_odoo_levantar.ps1
3. En http://127.0.0.1:8069 (usuario admin): SmartCommerce 360 > Generador de datos > Autogenerar datos. Resultado: 13.014 registros nuevos.
4. Descarga de fuentes_smartcommerce.zip, extracción en fuentes/generados y registro en fuentes/SHA256SUMS.txt.
5. pwsh scripts/02_verificar_api_odoo.ps1

Se usa 127.0.0.1 y no localhost: en Windows localhost resuelve primero a IPv6 (::1) y, como el puerto se publica solo en IPv4, cada conexión tardaba unos 21 segundos (medido durante el diagnóstico).

## Estructuras comerciales en Odoo

| Modelo                   | Campos                                                                                  | Clave de negocio          |
| ------------------------ | --------------------------------------------------------------------------------------- | ------------------------- |
| smartcommerce.cliente    | id_cliente, nombre, edad, ciudad                                                        | id_cliente                |
| smartcommerce.categoria  | id_categoria, nombre                                                                    | id_categoria              |
| smartcommerce.producto   | id_producto, nombre, id_categoria, precio, costo                                        | id_producto               |
| smartcommerce.sucursal   | id_sucursal, nombre, ciudad                                                             | id_sucursal               |
| smartcommerce.inventario | id_producto, id_sucursal, stock                                                         | id_producto + id_sucursal |
| smartcommerce.venta      | id_venta, id_cliente, id_sucursal, fecha                                                | id_venta                  |
| smartcommerce.detalle    | id_detalle, id_venta, id_producto, cantidad, precio_unitario, descuento, costo_unitario | id_detalle                |

Los identificadores son campos Char con restricción UNIQUE; el módulo no define relaciones Many2one. Las relaciones son lógicas, por código de negocio, y por eso la integridad referencial se valida explícitamente aquí y nuevamente durante el ETL. La entidad detalles incluye costo_unitario, que se usará como costo unitario aplicado en Fact_Ventas.

Modelo relacional lógico:

- categoria 1 - N producto (id_categoria)
- cliente 1 - N venta (id_cliente)
- sucursal 1 - N venta (id_sucursal)
- venta 1 - N detalle (id_venta)
- producto 1 - N detalle (id_producto)
- producto N - M sucursal mediante inventario (id_producto + id_sucursal)

## Servicio de extracción

| Elemento      | Valor                                                                                                            |
| ------------- | ---------------------------------------------------------------------------------------------------------------- |
| Endpoint      | GET {ODOO_URL}/smartcommerce/api/{entidad}                                                                       |
| Entidades     | clientes, categorias, productos, sucursales, inventario, ventas, detalles                                        |
| Autenticación | Sesión de Odoo: POST /web/session/authenticate (JSON-RPC con db, login y password) devuelve la cookie session_id |
| Parámetros    | offset entero >= 0 (por defecto 0); limit entero entre 1 y 2000 (por defecto 1000)                               |
| Orden         | id ascendente, lo que hace estable la paginación                                                                 |
| Respuesta     | JSON con total, offset, limit y data (lista de registros)                                                        |
| Errores       | 404 entidad desconocida; 400 parámetros inválidos; sin sesión redirige a /web/login                              |

Estrategia de paginación: limit = 2000 y offset incrementado en 2000 hasta alcanzar total.

## Verificación de registros (limit 2000)

| Entidad    | Esperado | TotalApi | Extraidos | Paginas | ClavesUnicas | Estado |     | --- | --- | --- | --- | --- | --- | --- |
| clientes   | 500      | 500      | 500       | 1       | 500          | OK     |     |     |     |     |     |     |     |     |
| categorias | 10       | 10       | 10        | 1       | 10           | OK     |     |     |     |     |     |     |     |     |
| productos  | 100      | 100      | 100       | 1       | 100          | OK     |     |     |     |     |     |     |     |     |
| sucursales | 4        | 4        | 4         | 1       | 4            | OK     |     |     |     |     |     |     |     |     |
| inventario | 400      | 400      | 400       | 1       | 400          | OK     |     |     |     |     |     |     |     |     |
| ventas     | 3000     | 3000     | 3000      | 2       | 3000         | OK     |     |     |     |     |     |     |     |     |
| detalles   | 9000     | 9000     | 9000      | 5       | 9000         | OK     |     |     |     |     |     |     |     |     |

Clientes con al menos una venta en Odoo: 500. Rango de fechas de ventas: 2025-12-01 a 2026-11-30.

## Integridad referencial

| Relacion                                          | Registros | Huerfanos | Estado |     | --- | --- | --- | --- |
| ventas.id_cliente -> clientes.id_cliente          | 3000      | 0         | OK     |     |     |     |     |     |
| ventas.id_sucursal -> sucursales.id_sucursal      | 3000      | 0         | OK     |     |     |     |     |     |
| detalles.id_venta -> ventas.id_venta              | 9000      | 0         | OK     |     |     |     |     |     |
| detalles.id_producto -> productos.id_producto     | 9000      | 0         | OK     |     |     |     |     |     |
| productos.id_categoria -> categorias.id_categoria | 100       | 0         | OK     |     |     |     |     |     |
| inventario.id_producto -> productos.id_producto   | 400       | 0         | OK     |     |     |     |     |     |
| inventario.id_sucursal -> sucursales.id_sucursal  | 400       | 0         | OK     |     |     |     |     |     |

## Tratamiento de errores

| Prueba                      | Esperado                          | Obtenido               | Mensaje                           | Estado |     | --- | --- | --- | --- | --- |
| Entidad inexistente         | HTTP 404                          | HTTP 404               | Entidad desconocida               | OK     |     |     |     |     |     |     |
| limit fuera de rango (5000) | HTTP 400                          | HTTP 400               | offset >= 0; limit entre 1 y 2000 | OK     |     |     |     |     |     |     |
| offset negativo             | HTTP 400                          | HTTP 400               | offset >= 0; limit entre 1 y 2000 | OK     |     |     |     |     |     |     |
| limit no numérico           | HTTP 400                          | HTTP 400               | offset >= 0; limit entre 1 y 2000 | OK     |     |     |     |     |     |     |
| Sin sesión                  | Sin datos (redirige a /web/login) | HTTP 200 -> /web/login |                                   | OK     |     |     |     |     |     |     |

## Archivos generados (fuentes/generados)

| Archivo                   | Bytes  | Registros                   | SHA256           |     | --- | --- | --- | --- |
| LEEME.txt                 | 281    | -                           | b80b081549963d16 |     |     |     |     |     |
| tendencias.csv            | 2938   | 50 filas                    | fd733c4bb5ae1a91 |     |     |     |     |     |
| ventas_historicas.csv     | 336736 | 5000 filas                  | 802c16d04bc3f4ae |     |     |     |     |     |
| ventas_postgresql.sql     | 457244 | alternativa, no se ejecuta  | f103aa88474c75c8 |     |     |     |     |     |
| ventas_sqlserver.sql      | 457332 | 2000 ventas + 6000 detalles | 58331eacfdbbf471 |     |     |     |     |     |
| fuentes_smartcommerce.zip | 241935 | -                           | 87b8cc59367e57c4 |     |     |     |     |     |

Reproducibilidad comprobada: los 4 archivos regenerados localmente con generador.py y exportaciones.py del módulo (semilla 3602026) coinciden byte a byte (SHA256) con los descargados desde Odoo.

Los originales no se modifican; su integridad se comprueba con pwsh scripts/hash_fuentes.ps1 -Verificar. ventas_postgresql.sql se conserva como parte del paquete, pero no se ejecuta.

## Evidencias

- evidencias/fase1/verificacion_api.txt
- evidencias/fase1/imagenes_docker.txt, contenedores.txt y odoo_levantado.txt
- Captura del generador: evidencias/fase1/autogenerar_datos.png

## Criterios de cierre

- [x] Odoo 16 y módulo smartcommerce360 instalados y configurados
- [x] Autogenerar datos ejecutado: 13.014 registros
- [x] Estructuras y relaciones comerciales identificadas
- [x] Servicios de extracción verificados: autenticación, paginación, totales, claves, integridad y errores
- [x] Archivos generados registrados sin modificaciones
