import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/chat_ws_service.dart';

class ChatEnVivoScreen extends StatefulWidget {
  const ChatEnVivoScreen({super.key});

  @override
  State<ChatEnVivoScreen> createState() => _ChatEnVivoScreenState();
}

class _ChatEnVivoScreenState extends State<ChatEnVivoScreen> {
  final _ws = ChatWsService();
  final _controlador = TextEditingController();
  final _lista = <Map<String, dynamic>>[];
  StreamSubscription<Map<String, dynamic>>? _suscripcion;
  late final String _autor;

  @override
  void initState() {
    super.initState();
    _autor =
        FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'anónimo';
    _suscripcion =
        _ws.mensajes.listen((m) => setState(() => _lista.insert(0, m)));
    _ws.conectar();
  }

  @override
  void dispose() {
    _suscripcion?.cancel();
    _ws.cerrar();
    _controlador.dispose();
    super.dispose();
  }

  void _enviar() {
    final texto = _controlador.text.trim();
    if (texto.isEmpty) return;
    _ws.enviar(_autor, texto);
    _controlador.clear();
  }

  String _textoEstado(EstadoWs e) => switch (e) {
    EstadoWs.conectado => 'Conectado',
    EstadoWs.conectando => 'Conectando...',
    EstadoWs.desconectado => 'Reconectando...',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat en vivo'),
        actions: [
          ValueListenableBuilder<EstadoWs>(
            valueListenable: _ws.estado,
            builder: (context, estado, child) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: Text(_textoEstado(estado))),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _lista.isEmpty
                ? const Center(child: Text('Aún no hay mensajes'))
                : ListView.builder(
              reverse: true,
              itemCount: _lista.length,
              itemBuilder: (context, i) {
                final m = _lista[i];
                if (m['tipo'] != null) {
                  final extra = m['conectados'] != null
                      ? ' (${m['conectados']} conectados)'
                      : '';
                  return ListTile(
                    dense: true,
                    title: Text('${m['texto']}$extra',
                        style: const TextStyle(
                            fontStyle: FontStyle.italic)),
                  );
                }
                return ListTile(
                  title: Text('${m['texto']}'),
                  subtitle: Text('${m['autor']}'),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controlador,
                    onSubmitted: (_) => _enviar(),
                    decoration:
                    const InputDecoration(hintText: 'Escribe un mensaje'),
                  ),
                ),
                IconButton(onPressed: _enviar, icon: const Icon(Icons.send)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}