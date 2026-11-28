import 'package:flutter/material.dart';

import 'red_bloque1_screen.dart';
import 'red_bloque2_screen.dart';

// Laboratorio de red de la actividad AI2 de PSP.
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
        ],
      ),
    );
  }
}
