# Fase 10 - Aplicación Flutter

Fecha de verificación: 2026-12-08 04:14

## Objetivo

Aplicación Flutter que consume la API REST de la Fase 9 y presenta los indicadores comerciales, el ranking de productos, el rendimiento por sucursal, los clústeres y los clientes segmentados, con estados de carga, vacío y error de conexión, sin valores estáticos.

## Arquitectura

- Proyecto app/ (paquete sc360_app), Flutter 3.47.5 • channel stable • https://github.com/flutter/flutter.git; plataformas Android, web y Windows.
- Única dependencia externa: http. Los gráficos (líneas y barras) se dibujan con widgets y CustomPainter para no depender de librerías de gráficos.
- Todos los datos provienen de la API en tiempo de ejecución; el código no contiene valores de negocio.
- Código: 13 archivos Dart (1458 líneas) en lib/.

| Carpeta o archivo         | Contenido                                                                                                               |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| lib/config.dart           | URL base de la API según la plataforma o --dart-define                                                                  |
| lib/api/cliente_api.dart  | Cliente HTTP: tiempo de espera, decodificación UTF-8 y conversión de errores a ApiExcepcion (conexión, servidor, datos) |
| lib/api/servicios.dart    | Una función por servicio de la API                                                                                      |
| lib/modelos/modelos.dart  | Modelos construidos desde el JSON de la API                                                                             |
| lib/widgets/estado.dart   | Estados de carga, vacío y error (con Reintentar) y VistaAsincrona                                                       |
| lib/widgets/graficos.dart | Tarjetas de indicador, barras, gráfico de líneas y colores por clúster                                                  |
| lib/widgets/formato.dart  | Formato de montos, enteros, porcentajes y fechas                                                                        |
| lib/vistas/               | Las cinco vistas de la aplicación                                                                                       |
| test/modelos_test.dart    | Pruebas con las respuestas reales de la API (test/fixtures, copiadas de evidencias/fase9/respuestas)                    |

## Vistas y servicios consumidos

| Vista       | Contenido                                                                                                                                                                              | Servicios de la API                            |
| ----------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| Indicadores | 7 tarjetas (ingresos netos, unidades, clientes, margen, ventas, margen %, ticket promedio), filtros de sucursal, categoría y rango de fechas, y evolución mensual de ingresos y margen | /catalogos, /indicadores, /indicadores/mensual |
| Productos   | Ranking por ingresos o unidades (top 5, 10, 20 o 50) con categoría, ventas, margen y participación                                                                                     | /productos/ranking                             |
| Sucursales  | Tarjeta por sucursal con ingresos, margen, ventas, unidades, clientes, ticket y participación                                                                                          | /sucursales                                    |
| Clústeres   | Modelo vigente (k, semilla, variables, Silhouette) y perfil, interpretación y uso comercial de cada segmento                                                                           | /clusters                                      |
| Clientes    | Búsqueda por nombre o código, filtro por clúster, paginación de 20 y detalle del cliente                                                                                               | /catalogos, /segmentacion                      |

## Estados de la interfaz

| Estado          | Comportamiento                                                                                                                           |
| --------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| Carga           | Indicador de progreso mientras se consulta la API                                                                                        |
| Sin información | Mensaje cuando la consulta no devuelve datos (por ejemplo, filtros sin ventas o búsqueda sin clientes), manteniendo los filtros visibles |
| Sin conexión    | Mensaje "Sin conexión con la API" con la URL usada, la indicación para levantar la API y el botón Reintentar                             |
| Error de la API | Mensaje devuelto por la API con su estado HTTP y código (por ejemplo, 404 PRODUCTO_NO_ENCONTRADO) y el botón Reintentar                  |

## Configuración de la URL de la API

| Plataforma                    | URL por defecto                                                                |
| ----------------------------- | ------------------------------------------------------------------------------ |
| Web (Edge o Chrome) y Windows | http://127.0.0.1:8000/api/v1                                                   |
| Emulador de Android           | http://10.0.2.2:8000/api/v1 (dirección del equipo anfitrión desde el emulador) |
| Otro servidor                 | flutter run --dart-define=API_BASE_URL=http://servidor:8000/api/v1             |

En Android se agregó el permiso INTERNET y usesCleartextTraffic para permitir HTTP local. La API escucha en 0.0.0.0 y el firewall de Windows debe permitir Python en redes privadas.

## Ejecución

1. Iniciar la API (dejar la ventana abierta): pwsh scripts/13_api.ps1 -Iniciar
2. Ejecutar la aplicación: pwsh scripts/14_flutter.ps1 -Ejecutar -Dispositivo edge (también chrome, windows o el id del emulador). Si la API no está activa, el script la levanta en otra ventana.
3. En el emulador: cd app y luego flutter run -d emulator-5554 (el id se obtiene con flutter devices).

Si el emulador aparece como offline: detenerlo (adb -s emulator-5554 emu kill), reiniciar adb (adb kill-server y adb start-server) y arrancarlo sin la instantánea guardada (emulator -avd ID -no-snapshot-load, o Cold Boot Now en el Device Manager de Android Studio).

## Verificación

Script: pwsh scripts/14_flutter.ps1 (evidencia en evidencias/fase10/flutter.txt).

| Paso                                          | Resultado                                                                      |
| --------------------------------------------- | ------------------------------------------------------------------------------ |
| Dependencias (flutter pub get)                | OK                                                                             |
| Análisis estático (flutter analyze)           | Sin observaciones                                                              |
| Pruebas (flutter test)                        | 11 pruebas en OK: 7 de modelos con respuestas reales de la API y 4 de formato  |
| Compilación web (flutter build web --release) | OK                                                                             |
| Ejecución con la API en vivo                  | Revisada manualmente por el autor: las cinco vistas cargan datos reales del DW |

## Guía de demostración

| Paso | Acción                                        | Resultado esperado                                                                                |
| ---- | --------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| 1    | Indicadores sin filtros                       | Ingresos netos $39,246,958.88; 58,679 unidades; 500 clientes; margen $11,672,936.93; 9,650 ventas |
| 2    | Indicadores con sucursal Quito                | Ingresos $10,056,882.31 y 2,438 ventas (iguales al dashboard de Power BI)                         |
| 3    | Productos por ingresos                        | Puesto 1: P100 con $860,612.86                                                                    |
| 4    | Sucursales                                    | 4 sucursales; participaciones que suman 100 %                                                     |
| 5    | Clústeres                                     | Modelo k = 3, Silhouette 0.3094; Alto valor con 207 clientes y 51.25 % de los ingresos            |
| 6    | Clientes, filtro Alto valor                   | 207 clientes; al tocar un cliente se abre su detalle                                              |
| 7    | Detener la API (Ctrl + C) y pulsar Reintentar | Pantalla "Sin conexión con la API"                                                                |
| 8    | Volver a iniciar la API y pulsar Reintentar   | La vista se recupera con los datos                                                                |

## Criterios de cierre

- [x] Aplicación Flutter que consume los servicios REST de la API
- [x] Dashboard de indicadores
- [x] Ranking de productos
- [x] Rendimiento por sucursal
- [x] Resumen de clústeres
- [x] Consulta de clientes segmentados
- [x] Estados de carga, sin información y error de conexión
- [x] Sin valores estáticos: todos los datos provienen de la API
