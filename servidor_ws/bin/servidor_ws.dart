import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// Todos los clientes conectados en este momento.
final _clientes = <WebSocketChannel>{};

// Envía un mensaje a todos los clientes conectados.
void _difundir(Map<String, dynamic> datos) {
  final texto = jsonEncode(datos);
  for (final c in _clientes.toList()) {
    try {
      c.sink.add(texto);
    } catch (_) {
      _clientes.remove(c); // el cliente ya se había cerrado
    }
  }
}

void _avisoSistema(String texto) =>
    _difundir({'tipo': 'sistema', 'texto': texto, 'conectados': _clientes.length});

void main() async {
  final puerto = int.parse(Platform.environment['PUERTO'] ?? '8081');

  final manejador = webSocketHandler((WebSocketChannel canal, String? _) {
    _clientes.add(canal);
    print('Cliente conectado (${_clientes.length} en total)');
    _avisoSistema('Alguien se ha conectado');

    canal.stream.listen(
          (dato) {
        // Lo que manda el cliente no se da por bueno: se valida antes de repartirlo.
        try {
          final json = jsonDecode(dato as String);
          final texto = (json is Map ? json['texto'] : null);
          final autor = (json is Map ? json['autor'] : null);
          if (texto is! String || texto.trim().isEmpty || texto.length > 500) {
            canal.sink.add(jsonEncode(
                {'tipo': 'error', 'texto': 'Mensaje no válido (1 a 500 caracteres)'}));
            return;
          }
          final nombre = (autor is String && autor.trim().isNotEmpty)
              ? autor.trim()
              : 'anónimo';
          _difundir({
            'autor': nombre.length > 30 ? nombre.substring(0, 30) : nombre,
            'texto': texto.trim(),
          });
        } catch (_) {
          canal.sink.add(jsonEncode(
              {'tipo': 'error', 'texto': 'El mensaje no tiene el formato esperado'}));
        }
      },
      onDone: () {
        _clientes.remove(canal);
        print('Cliente desconectado (${_clientes.length} en total)');
        _avisoSistema('Alguien se ha desconectado');
      },
      onError: (_) => _clientes.remove(canal),
    );
  });

  final servidor = await io.serve(manejador, InternetAddress.anyIPv4, puerto);
  print('Servidor WebSocket escuchando en ws://localhost:${servidor.port}');
}