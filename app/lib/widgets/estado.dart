import 'package:flutter/material.dart';

import '../api/cliente_api.dart';

/// Estado de carga.
class Cargando extends StatelessWidget {
  const Cargando({super.key, this.mensaje = 'Cargando información de la API...'});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 12),
        Text(mensaje),
      ]),
    );
  }
}

/// Estado sin información.
class VistaVacia extends StatelessWidget {
  const VistaVacia({super.key, this.mensaje = 'No hay información para mostrar.'});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.inbox_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(mensaje, textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

/// Estado de error: distingue la falta de conexión de los errores devueltos por la API.
class VistaError extends StatelessWidget {
  const VistaError({super.key, required this.error, required this.onReintentar});

  final Object error;
  final VoidCallback onReintentar;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final esConexion = e is ApiExcepcion && e.tipo == TipoErrorApi.conexion;
    final mensaje = e is ApiExcepcion ? e.mensaje : 'Error inesperado: $e';
    final codigo = e is ApiExcepcion && e.codigo != null ? 'HTTP ${e.estado ?? ''} · ${e.codigo}' : null;
    final texto = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(esConexion ? Icons.wifi_off : Icons.error_outline, size: 56, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(esConexion ? 'Sin conexión con la API' : 'No se pudo obtener la información', style: texto.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(mensaje, textAlign: TextAlign.center),
            if (codigo != null) ...[const SizedBox(height: 4), Text(codigo, style: texto.bodySmall)],
            if (esConexion) ...[
              const SizedBox(height: 8),
              Text('Verifica que la API esté en ejecución: pwsh scripts/13_api.ps1 -Iniciar', style: texto.bodySmall, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onReintentar, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
          ]),
        ),
      ),
    );
  }
}

/// Muestra carga, error, vacío o contenido según el estado de una consulta a la API.
class VistaAsincrona<T> extends StatelessWidget {
  const VistaAsincrona({
    super.key,
    required this.futuro,
    required this.constructor,
    required this.onReintentar,
    this.estaVacio,
    this.mensajeVacio = 'No hay información para mostrar.',
  });

  final Future<T> futuro;
  final Widget Function(BuildContext context, T datos) constructor;
  final VoidCallback onReintentar;
  final bool Function(T datos)? estaVacio;
  final String mensajeVacio;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: futuro,
      builder: (context, estado) {
        if (estado.connectionState != ConnectionState.done) return const Cargando();
        if (estado.hasError) return VistaError(error: estado.error!, onReintentar: onReintentar);
        final datos = estado.data as T;
        if (estaVacio?.call(datos) ?? false) return VistaVacia(mensaje: mensajeVacio);
        return constructor(context, datos);
      },
    );
  }
}
