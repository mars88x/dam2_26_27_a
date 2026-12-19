import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// La dirección se puede cambiar con --dart-define=WS_URL=ws://...
const _urlWs = String.fromEnvironment('WS_URL', defaultValue: 'ws://localhost:8081');

enum EstadoWs { conectando, conectado, desconectado }

class ChatWsService {
  final _mensajes = StreamController<Map<String, dynamic>>.broadcast();
  final estado = ValueNotifier<EstadoWs>(EstadoWs.desconectado);
  WebSocketChannel? _canal;
  StreamSubscription? _suscripcion;
  Timer? _reintento;
  int _intentos = 0;
  bool _cerrado = false;

  Stream<Map<String, dynamic>> get mensajes => _mensajes.stream;

  void conectar() {
    if (_cerrado) return;
    estado.value = EstadoWs.conectando;
    final canal = WebSocketChannel.connect(Uri.parse(_urlWs));
    _canal = canal;
    canal.ready.then((_) {
      _intentos = 0;
      if (!_cerrado) estado.value = EstadoWs.conectado;
    }, onError: (_) {});
    _suscripcion = canal.stream.listen(
          (dato) {
        final json = jsonDecode(dato as String);
        if (json is Map<String, dynamic>) _mensajes.add(json);
      },
      onDone: _reconectar,
      onError: (_) => _reconectar(),
    );
  }

  // Espera 1, 2, 4, 8... segundos (máximo 30) y vuelve a conectar.
  void _reconectar() {
    if (_cerrado || (_reintento?.isActive ?? false)) return;
    _suscripcion?.cancel();
    estado.value = EstadoWs.desconectado;
    final espera = Duration(seconds: min(30, 1 << _intentos));
    _intentos++;
    _reintento = Timer(espera, conectar);
  }

  void enviar(String autor, String texto) {
    if (estado.value != EstadoWs.conectado) return;
    _canal?.sink.add(jsonEncode({'autor': autor, 'texto': texto}));
  }

  void cerrar() {
    _cerrado = true;
    _reintento?.cancel();
    _suscripcion?.cancel();
    _canal?.sink.close();
    _mensajes.close();
  }
}