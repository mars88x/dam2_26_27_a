import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../red/pool_peticiones.dart';
import '../red/traza.dart';

class RedBloque2Screen extends StatefulWidget {
  const RedBloque2Screen({super.key});

  @override
  State<RedBloque2Screen> createState() => _RedBloque2ScreenState();
}

class _RedBloque2ScreenState extends State<RedBloque2Screen> {
  final Map<int, int> _resultados = {};
  bool _ejecutando = false;

  Future<void> _medir(int k) async {
    final prefijo = DateTime.now().microsecondsSinceEpoch;

    final peticiones = List.generate(
      32,
      (i) => Peticion(id: 'pool-$prefijo-$i', retardo: 300),
    );

    final pool = PoolPeticiones(k: k);
    final tiempo = await pool.ejecutar(peticiones);

    if (!mounted) return;

    setState(() {
      _resultados[k] = tiempo;
    });
  }

  Future<void> _ejecutarPrueba(int k) async {
    setState(() => _ejecutando = true);
    Traza.limpiar();

    try {
      await _medir(k);
    } finally {
      if (mounted) {
        setState(() => _ejecutando = false);
      }
    }
  }

  Future<void> _medirTodos() async {
    setState(() {
      _ejecutando = true;
      _resultados.clear();
    });

    Traza.limpiar();

    try {
      for (final k in [1, 4, 8, 16]) {
        if (!mounted) return;
        await _medir(k);
      }

      if (!mounted) return;

      Traza.anota('RESUMEN DE MEDICIONES');

      for (final entrada in _resultados.entries) {
        Traza.anota('K=${entrada.key}: ${entrada.value} ms');
      }
    } finally {
      if (mounted) {
        setState(() => _ejecutando = false);
      }
    }
  }

  Future<void> _probarFallos() async {
    setState(() => _ejecutando = true);
    Traza.limpiar();

    final prefijo = DateTime.now().microsecondsSinceEpoch;

    final peticiones = [
      Peticion(id: 'normal-$prefijo', retardo: 300),
      Peticion(id: 'fallo-$prefijo', retardo: 300, fallosIniciales: 2),
    ];

    try {
      await PoolPeticiones(k: 2).ejecutar(peticiones);
    } finally {
      if (mounted) {
        setState(() => _ejecutando = false);
      }
    }
  }

  Future<void> _copiarTraza() async {
    await Clipboard.setData(ClipboardData(text: Traza.comoTexto()));

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Traza copiada')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bloque 2 - Pool')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Peticiones concurrentes',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '32 peticiones con 300 ms de retardo '
            'cada una.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in [1, 4, 8, 16])
                ElevatedButton(
                  onPressed: _ejecutando ? null : () => _ejecutarPrueba(k),
                  child: Text('Probar K = $k'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _ejecutando ? null : _medirTodos,
            child: const Text('Ejecutar todas las mediciones'),
          ),
          OutlinedButton(
            onPressed: _ejecutando ? null : _probarFallos,
            child: const Text('Provocar fallo y reintentos'),
          ),
          if (_ejecutando) const LinearProgressIndicator(),
          const SizedBox(height: 20),
          const Text(
            'Resultados',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          for (final k in [1, 4, 8, 16])
            ListTile(
              title: Text('K = $k'),
              trailing: Text(
                _resultados.containsKey(k)
                    ? '${_resultados[k]} ms'
                    : 'Pendiente',
              ),
            ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Registro de peticiones',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              IconButton(
                onPressed: _copiarTraza,
                icon: const Icon(Icons.copy),
                tooltip: 'Copiar traza',
              ),
            ],
          ),
          ValueListenableBuilder<int>(
            valueListenable: Traza.cambios,
            builder: (context, value, child) {
              return SelectableText(
                Traza.lineas.isEmpty
                    ? 'Todavia no hay trazas.'
                    : Traza.comoTexto(),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              );
            },
          ),
        ],
      ),
    );
  }
}
