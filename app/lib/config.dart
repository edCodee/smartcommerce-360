import 'package:flutter/foundation.dart';

/// URL base de la API REST. Se puede cambiar sin tocar el código:
/// flutter run --dart-define=API_BASE_URL=http://servidor:8000/api/v1
class Config {
  static const String _definida = String.fromEnvironment('API_BASE_URL');

  static String get urlBase {
    if (_definida.isNotEmpty) return _definida;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api/v1'; // emulador de Android -> equipo anfitrión
    }
    return 'http://127.0.0.1:8000/api/v1';
  }
}
