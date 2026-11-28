import 'package:flutter/material.dart';

import 'red_bloque1_screen.dart';
import 'red_bloque2_screen.dart';
import 'red_bloque3_screen.dart';
import 'red_bloque4_screen.dart';

class RedScreen extends StatelessWidget {
  const RedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Laboratorio de red (AI2)')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.hourglass_bottom),
            title: const Text('Bloque 1 - Esperar o calcular'),
            subtitle: const Text('Red con await, jsonDecode en un isolate'),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const RedBloque1Screen())),
          ),
          ListTile(
            leading: const Icon(Icons.sync),
            title: const Text('Bloque 2 - Varias peticiones a la vez'),
            subtitle: const Text('Pool, concurrencia y reintentos'),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const RedBloque2Screen())),
          ),
          ListTile(
            leading: const Icon(Icons.content_copy),
            title: const Text('Bloque 3 - No pedir dos veces lo mismo'),
            subtitle: const Text('Peticiones duplicadas y sincronizacion'),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const RedBloque3Screen())),
          ),
          ListTile(
            leading: const Icon(Icons.low_priority),
            title: const Text('Bloque 4 · Lo del usuario primero'),
            subtitle: const Text('Cola con prioridad y sincronización de fondo'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RedBloque4Screen()),
            ),
          ),
        ],
      ),
    );
  }
}
