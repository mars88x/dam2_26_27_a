import 'package:http/http.dart' as http;

import 'api_pruebas.dart';
import 'traza.dart';

class RecursosService {
  final Map<String, Future<http.Response>> _enCurso = {};

  Future<http.Response> pedirRecurso(String id) async {
    if (_enCurso.containsKey(id)) {
      Traza.anota('Reutilizando peticion: $id');
      return _enCurso[id]!;
    }

    final peticion = descargar(id);
    _enCurso[id] = peticion;

    try {
      return await peticion;
    } finally {
      _enCurso.remove(id);
    }
  }

  Future<http.Response> descargar(String id) async {
    Traza.anota('Solicitando recurso: $id');

    final respuesta = await http.get(
      urlApi('/recurso', {'id': id, 'ms': '200'}),
    );

    if (respuesta.statusCode != 200) {
      throw Exception('HTTP ${respuesta.statusCode}');
    }

    return respuesta;
  }
}
