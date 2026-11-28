import 'package:flutter/foundation.dart';

// Dónde está la Cloud Function de pruebas (emulador de Firebase, puerto 5001).
// El emulador de Android ve el ordenador como 10.0.2.2; Chrome, como 127.0.0.1.
const _proyecto = 'prueba1-22fe9';

String get _host =>
    (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        ? '10.0.2.2'
        : '127.0.0.1';

Uri urlApi(String ruta, [Map<String, String>? parametros]) {
  return Uri(
    scheme: 'http',
    host: _host,
    port: 5001,
    path: '/$_proyecto/us-central1/api$ruta',
    queryParameters: parametros,
  );
}
