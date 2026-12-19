import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

// La URL no va fija: se puede cambiar con --dart-define=CLIMA_URL=...
// Open-Meteo es pública y no necesita clave.
const _urlBase = String.fromEnvironment(
  'CLIMA_URL',
  defaultValue: 'https://api.open-meteo.com/v1/forecast',
);

class Clima {
  final double temperatura;
  final double viento;
  final DateTime hora;

  const Clima({
    required this.temperatura,
    required this.viento,
    required this.hora,
  });

  factory Clima.fromJson(Map<String, dynamic> json) => Clima(
    temperatura: (json['temperature'] as num).toDouble(),
    viento: (json['windspeed'] as num).toDouble(),
    hora: DateTime.parse(json['time'] as String),
  );
}

class ClimaException implements Exception {
  final String mensaje;
  ClimaException(this.mensaje);
  @override
  String toString() => mensaje;
}

class ClimaService {
  // Devuelve null si la API responde bien pero sin datos (estado "vacío").
  Future<Clima?> obtener({double lat = 40.4168, double lon = -3.7038}) async {
    final uri = Uri.parse(_urlBase).replace(queryParameters: {
      'latitude': '$lat',
      'longitude': '$lon',
      'current_weather': 'true',
    });

    // Dos intentos como máximo: el original y un reintento.
    for (var intento = 1;; intento++) {
      try {
        final r = await http.get(uri).timeout(const Duration(seconds: 8));
        if (r.statusCode != 200) {
          throw ClimaException('El servidor respondió ${r.statusCode}');
        }
        final datos = jsonDecode(r.body) as Map<String, dynamic>;
        final actual = datos['current_weather'];
        if (actual == null) return null;
        return Clima.fromJson(actual as Map<String, dynamic>);
      } on TimeoutException {
        if (intento == 2) throw ClimaException('Se agotó el tiempo de espera');
      } on http.ClientException {
        if (intento == 2) throw ClimaException('No hay conexión con el servidor');
      } on FormatException {
        throw ClimaException('La respuesta no tiene el formato esperado');
      } on TypeError {
        throw ClimaException('La respuesta no tiene el formato esperado');
      }
    }
  }
}