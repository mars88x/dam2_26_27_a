import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../red/cola_prioridad.dart';
import '../red/traza.dart';

// Bloque 4: lo del usuario primero.
class RedBloque4Screen extends StatefulWidget {
  const RedBloque4Screen({super.key});

  @override
  State<RedBloque4Screen> createState() => _RedBloque4ScreenState();
}

class _RedBloque4ScreenState extends State<RedBloque4Screen> {
  static const int _sinLimite = 1000000;

  int _k = 1;
  int _adelantos = 3;
  bool _ocupado = false;
  int _ejecucion = 0;
  Timer? _temporizador;

  String get _adelantosTexto => _adelantos >= _sinLimite ? 'sin límite' : '$_adelantos';

  @override
  void dispose() {
    _temporizador?.cancel();
    super.dispose();
  }

  ColaPrioridad _nuevaCola() {
    _ejecucion++;
    return ColaPrioridad(
      k: _k,
      maxAdelantos: _adelantos,
      prefijo: 'b4-$_ejecucion',
    );
  }

  // Escenario 1: hay 5 de fondo esperando y llegan 3 del usuario.
  // Las del usuario tienen que adelantar a las de fondo.
  Future<void> _escenario1() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final cola = _nuevaCola();
      Traza.anota('--- ESCENARIO 1: el usuario adelanta al fondo '
          '(K=$_k, adelantos máx=$_adelantosTexto) ---');
      final todas = <Future<void>>[];
      for (var i = 0; i < 5; i++) {
        todas.add(cola.pedir(Origen.fondo));
      }
      for (var i = 0; i < 3; i++) {
        todas.add(cola.pedir(Origen.usuario));
      }
      await Future.wait(todas);
      Traza.anota('--- FIN ESCENARIO 1 ---');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  // Escenario 2: hay 2 de fondo esperando y el usuario pide cada 150 ms
  // (20 peticiones, 3 segundos), más rápido de lo que se atiende. Aun así las
  // de fondo tienen que ejecutarse mientras el usuario sigue pidiendo.
  Future<void> _escenario2() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final cola = _nuevaCola();
      Traza.anota('--- ESCENARIO 2: el usuario no para de pedir '
          '(K=$_k, adelantos máx=$_adelantosTexto) ---');
      final todas = <Future<void>>[];
      todas.add(cola.pedir(Origen.usuario));
      todas.add(cola.pedir(Origen.fondo));
      todas.add(cola.pedir(Origen.fondo));

      final fin = Completer<void>();
      var enviadas = 0;
      _temporizador = Timer.periodic(const Duration(milliseconds: 150), (t) {
        todas.add(cola.pedir(Origen.usuario));
        enviadas++;
        if (enviadas >= 20) {
          t.cancel();
          Traza.anota('(el usuario deja de pedir)');
          fin.complete();
        }
      });
      await fin.future;
      await Future.wait(todas);
      Traza.anota('--- FIN ESCENARIO 2 ---');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bloque 4 · Lo del usuario primero')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Peticiones a la vez (K)'),
            Wrap(
              spacing: 8,
              children: [
                for (final k in [1, 2, 4])
                  ChoiceChip(
                    label: Text('$k'),
                    selected: _k == k,
                    onSelected: _ocupado ? null : (_) => setState(() => _k = k),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Veces seguidas que el usuario puede adelantar al fondo'),
            Wrap(
              spacing: 8,
              children: [
                for (final a in [1, 3, 5, _sinLimite])
                  ChoiceChip(
                    label: Text(a >= _sinLimite ? 'sin límite' : '$a'),
                    selected: _adelantos == a,
                    onSelected:
                        _ocupado ? null : (_) => setState(() => _adelantos = a),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: _ocupado ? null : _escenario1,
                  child: const Text('1. El usuario adelanta'),
                ),
                FilledButton(
                  onPressed: _ocupado ? null : _escenario2,
                  child: const Text('2. El fondo acaba igualmente'),
                ),
              ],
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () => Clipboard.setData(
                      ClipboardData(text: Traza.comoTexto())),
                  child: const Text('Copiar traza'),
                ),
                TextButton(
                  onPressed: Traza.limpiar,
                  child: const Text('Limpiar'),
                ),
              ],
            ),
            Expanded(
              child: ValueListenableBuilder<int>(
                valueListenable: Traza.cambios,
                builder: (context, _, __) {
                  return ListView(
                    children: [
                      for (final linea in Traza.lineas)
                        Text(linea, style: const TextStyle(fontSize: 11)),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
