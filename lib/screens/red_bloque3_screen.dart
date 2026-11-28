import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../red/recursos_service.dart';
import '../red/traza.dart';

class RedBloque3Screen extends StatefulWidget {
  const RedBloque3Screen({super.key});

  @override
  State<RedBloque3Screen> createState() => _RedBloque3ScreenState();
}

class _RedBloque3ScreenState extends State<RedBloque3Screen> {
  final servicio = RecursosService();

  final pantallaA = GlobalKey<PantallaRecursoState>();
  final pantallaB = GlobalKey<PantallaRecursoState>();

  bool _ejecutando = false;
  int _progreso = 0;
  int _pantallaActual = 0;
  String _resultado = 'Pendiente de realizar';

  Future<void> _probar(bool proteccion) async {
    setState(() {
      _ejecutando = true;
      _progreso = 0;
      _resultado = 'Realizando pruebas...';
    });

    Traza.limpiar();

    final modo = proteccion ? 'CON PROTECCION' : 'SIN PROTECCION';

    final prefijo = DateTime.now().microsecondsSinceEpoch;

    Traza.anota('INICIO: 100 pruebas $modo');

    try {
      for (int i = 0; i < 100; i++) {
        if (!mounted) return;

        final id = 'mensaje-$prefijo-$i';

        await Future.wait([
          pantallaA.currentState!.solicitar(id, proteccion),
          pantallaB.currentState!.solicitar(id, proteccion),
        ]);

        if (!mounted) return;

        setState(() {
          _progreso = i + 1;
        });
      }

      final llamadas = Traza.lineas
          .where((linea) => linea.contains('Solicitando recurso:'))
          .toList();

      final recursos = llamadas
          .map((linea) => linea.split('Solicitando recurso: ')[1])
          .toSet();

      final duplicadas = llamadas.length - recursos.length;

      final resumen =
          'Ejecuciones: $_progreso\n'
          'Total de llamadas: ${llamadas.length}\n'
          'Duplicadas: $duplicadas\n'
          'Recursos diferentes: ${recursos.length}';

      Traza.anota('RESULTADO $modo');
      Traza.anota(resumen);

      if (mounted) {
        setState(() {
          _resultado = resumen;
        });
      }
    } catch (e) {
      Traza.anota('ERROR: $e');

      if (mounted) {
        setState(() {
          _resultado = 'Error: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _ejecutando = false;
        });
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
      appBar: AppBar(title: const Text('Bloque 3 - Duplicados')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Peticiones duplicadas',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('Dos pantallas solicitan el mismo recurso.'),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton(
                onPressed: () {
                  setState(() => _pantallaActual = 0);
                },
                child: const Text('Pantalla A'),
              ),
              TextButton(
                onPressed: () {
                  setState(() => _pantallaActual = 1);
                },
                child: const Text('Pantalla B'),
              ),
            ],
          ),
          IndexedStack(
            index: _pantallaActual,
            children: [
              PantallaRecurso(
                key: pantallaA,
                nombre: 'Pantalla A',
                servicio: servicio,
              ),
              PantallaRecurso(
                key: pantallaB,
                nombre: 'Pantalla B',
                servicio: servicio,
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _ejecutando ? null : () => unawaited(_probar(false)),
            child: const Text('100 pruebas sin proteccion'),
          ),
          ElevatedButton(
            onPressed: _ejecutando ? null : () => unawaited(_probar(true)),
            child: const Text('100 pruebas con proteccion'),
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: _progreso / 100),
          const SizedBox(height: 8),
          Text('Ejecuciones: $_progreso/100'),
          const SizedBox(height: 20),
          const Text(
            'Resultados',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(_resultado),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Registro de peticiones'),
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

class PantallaRecurso extends StatefulWidget {
  final String nombre;
  final RecursosService servicio;

  const PantallaRecurso({
    super.key,
    required this.nombre,
    required this.servicio,
  });

  @override
  State<PantallaRecurso> createState() => PantallaRecursoState();
}

class PantallaRecursoState extends State<PantallaRecurso> {
  String estado = 'Esperando peticiones';

  Future<http.Response> solicitar(String id, bool proteccion) async {
    setState(() {
      estado = 'Solicitando $id';
    });

    Traza.anota('${widget.nombre} solicita $id');

    try {
      final respuesta = proteccion
          ? await widget.servicio.pedirRecurso(id)
          : await widget.servicio.descargar(id);

      if (mounted) {
        setState(() {
          estado = 'Recurso recibido: $id';
        });
      }

      return respuesta;
    } catch (e) {
      if (mounted) {
        setState(() {
          estado = 'Error al solicitar recurso';
        });
      }

      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.message),
        title: Text(widget.nombre),
        subtitle: Text(estado),
      ),
    );
  }
}
