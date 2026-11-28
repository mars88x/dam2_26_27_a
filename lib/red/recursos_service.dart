import 'package:http/http.dart' as http;
import 'api_pruebas.dart';
import 'traza.dart';

class RecursosService {
  // Mapa para anotar las descargas activas por su id
  final Map<String, Future<http.Response>> _descargasActivas = {};

  Future<http.Response> pedirRecurso(String id) async {
    // Busca si ya hay una descarga abierta para este id
    var tarea = _descargasActivas[id];

    if (tarea != null) {
      Traza.anota('Reutilizando peticion: $id');
      return tarea;
    }

    // Si es null crea la descarga nueva y la apunta en el mapa
    tarea = descargar(id);
    _descargasActivas[id] = tarea;

    // Espera a que termine y la quitamos del mapa al acabar bien o con error
    try {
      final respuesta = await tarea;
      return respuesta;
    } finally {
      _descargasActivas.remove(id);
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