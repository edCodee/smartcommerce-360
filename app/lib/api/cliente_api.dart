import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

enum TipoErrorApi { conexion, servidor, datos }

/// Error de la API con el formato {"error": {"estado", "codigo", "mensaje", "detalle"}}.
class ApiExcepcion implements Exception {
  ApiExcepcion(this.tipo, this.mensaje, {this.codigo, this.estado});

  final TipoErrorApi tipo;
  final String mensaje;
  final String? codigo;
  final int? estado;

  @override
  String toString() => mensaje;
}

class ClienteApi {
  ClienteApi({String? urlBase, http.Client? cliente})
      : urlBase = urlBase ?? Config.urlBase,
        _cliente = cliente ?? http.Client();

  final String urlBase;
  final http.Client _cliente;
  static const Duration _espera = Duration(seconds: 20);

  Future<Map<String, dynamic>> obtener(String ruta, [Map<String, String?> parametros = const {}]) async {
    final consulta = <String, String>{
      for (final e in parametros.entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
    };
    final uri = Uri.parse('$urlBase$ruta').replace(queryParameters: consulta.isEmpty ? null : consulta);
    http.Response respuesta;
    try {
      respuesta = await _cliente.get(uri, headers: const {'Accept': 'application/json'}).timeout(_espera);
    } on TimeoutException {
      throw ApiExcepcion(TipoErrorApi.conexion, 'La API no respondió a tiempo ($urlBase).');
    } on http.ClientException catch (e) {
      throw ApiExcepcion(TipoErrorApi.conexion, 'No se pudo conectar con la API ($urlBase): ${e.message}');
    } catch (_) {
      throw ApiExcepcion(TipoErrorApi.conexion, 'No se pudo conectar con la API ($urlBase).');
    }
    dynamic cuerpo;
    try {
      cuerpo = jsonDecode(utf8.decode(respuesta.bodyBytes));
    } on FormatException {
      throw ApiExcepcion(TipoErrorApi.datos, 'La API devolvió una respuesta que no es JSON (HTTP ${respuesta.statusCode}).',
          estado: respuesta.statusCode);
    }
    if (respuesta.statusCode >= 400) {
      final error = cuerpo is Map<String, dynamic> ? cuerpo['error'] : null;
      final mensaje = error is Map<String, dynamic> ? '${error['mensaje']}' : 'Error HTTP ${respuesta.statusCode}';
      final codigo = error is Map<String, dynamic> ? error['codigo'] as String? : null;
      throw ApiExcepcion(TipoErrorApi.servidor, mensaje, codigo: codigo, estado: respuesta.statusCode);
    }
    if (cuerpo is! Map<String, dynamic>) {
      throw ApiExcepcion(TipoErrorApi.datos, 'Formato de respuesta inesperado.');
    }
    return cuerpo;
  }
}

final ClienteApi api = ClienteApi();
