import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../red/recursos_service.dart';
import '../red/api_pruebas.dart';
import '../red/traza.dart';

class RedBloque3Screen extends StatefulWidget {
  const RedBloque3Screen({super.key});

  @override
  State<RedBloque3Screen> createState() => _RedBloque3ScreenState();
}

class _RedBloque3ScreenState extends State<RedBloque3Screen> {
  final servicio = RecursosService();

  bool _ejecutando = false;
  int _progreso = 0;
  String _resultado = 'Pendiente de realizar';

  Future<void> _probarSinProteccion() async {
    setState(() {
      _ejecutando = true;
      _progreso = 0;
      _resultado = 'Realizando pruebas...';
    });

    Traza.limpiar();

    try {
      final reinicio = await http.get(urlApi('/reiniciar'));

      if (reinicio.statusCode != 200) {
        throw Exception('Error al reiniciar');
      }

      Traza.anota('INICIO: 100 pruebas sin proteccion');

      final prefijo = DateTime.now().microsecondsSinceEpoch;

      for (int i = 0; i < 100; i++) {
        if (!mounted) return;

        final id = 'mensaje-$prefijo-$i';

        final pantallaA = PantallaA(servicio: servicio, id: id);

        final pantallaB = PantallaB(servicio: servicio, id: id);

        await Future.wait([pantallaA.solicitar(), pantallaB.solicitar()]);

        if (!mounted) return;

        setState(() {
          _progreso = i + 1;
        });
      }

      final respuesta = await http.get(urlApi('/contador'));

      if (respuesta.statusCode != 200) {
        throw Exception('Error al consultar contador');
      }

      final datos = jsonDecode(respuesta.body);

      final resumen =
          'Ejecuciones: 100\n'
          'Total de llamadas: ${datos['total']}\n'
          'Duplicadas: ${datos['duplicadas']}\n'
          'Recursos diferentes: ${datos['ids']}';

      Traza.anota('RESULTADO SIN PROTECCION');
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
      appBar: AppBar(title: const Text('Bloque 3 - Duplicados')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Peticiones duplicadas',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('Dos componentes solicitan el mismo recurso.'),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _ejecutando ? null : _probarSinProteccion,
            child: const Text('100 pruebas sin proteccion'),
          ),
          const ElevatedButton(
            onPressed: null,
            child: Text('100 pruebas con proteccion'),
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

class PantallaA extends StatelessWidget {
  final RecursosService servicio;
  final String id;

  const PantallaA({super.key, required this.servicio, required this.id});

  Future<http.Response> solicitar() {
    Traza.anota('Pantalla A solicita $id');
    return servicio.pedirRecurso(id);
  }

  @override
  Widget build(BuildContext context) {
    return Text('Pantalla A: $id');
  }
}

class PantallaB extends StatelessWidget {
  final RecursosService servicio;
  final String id;

  const PantallaB({super.key, required this.servicio, required this.id});

  Future<http.Response> solicitar() {
    Traza.anota('Pantalla B solicita $id');
    return servicio.pedirRecurso(id);
  }

  @override
  Widget build(BuildContext context) {
    return Text('Pantalla B: $id');
  }
}
