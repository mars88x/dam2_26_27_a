import 'package:http/http.dart' as http;

import 'api_pruebas.dart';
import 'traza.dart';

class RecursosService {
  Future<http.Response> pedirRecurso(String id) async {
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
