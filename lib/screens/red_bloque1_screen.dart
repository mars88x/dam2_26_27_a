import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../red/api_pruebas.dart';
import '../red/decodificacion.dart';
import '../red/traza.dart';

// Bloque 1: esperar a la red (await) frente a calcular (isolate).
class RedBloque1Screen extends StatefulWidget {
  const RedBloque1Screen({super.key});

  @override
  State<RedBloque1Screen> createState() => _RedBloque1ScreenState();
}

class _RedBloque1ScreenState extends State<RedBloque1Screen>
    with SingleTickerProviderStateMixin {
  static const int _elementos = 300000; // unos 50 MB de JSON

  // La animación que demuestra si la interfaz se congela: un icono que gira.
  late final AnimationController _giro = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  // Medimos el hueco entre un fotograma y el siguiente. Con la interfaz libre
  // son unos 16 ms; si el hilo se bloquea, el hueco dura lo mismo que el bloqueo.
  final Stopwatch _reloj = Stopwatch()..start();
  int _ultimoFotograma = 0;
  int _mayorPausa = 0;

  String? _texto; // el JSON descargado, para no pedirlo en cada prueba
  bool _ocupado = false;
  int _contador = 0;
  DecodificadorCancelable? _cancelable;

  @override
  void initState() {
    super.initState();
    _giro.addListener(_alFotograma);
  }

  void _alFotograma() {
    final ahora = _reloj.elapsedMilliseconds;
    final pausa = ahora - _ultimoFotograma;
    if (pausa > _mayorPausa) _mayorPausa = pausa;
    _ultimoFotograma = ahora;
  }

  @override
  void dispose() {
    _giro.dispose();
    _cancelable?.cerrar(); // si queda un isolate trabajando, se mata
    super.dispose();
  }

  // Pide el JSON grande a la función. Aquí se espera con await: mientras llega
  // la respuesta el hilo principal sigue libre.
  Future<String> _descargar() async {
    final reloj = Stopwatch()..start();
    final respuesta = await http.get(urlApi('/grande', {'n': '$_elementos'}));
    final texto = respuesta.body;
    reloj.stop();
    Traza.anota('RED: ${reloj.elapsedMilliseconds} ms para '
        '${(texto.length / 1048576).toStringAsFixed(1)} MB (con await)');
    return texto;
  }

  // Prepara el JSON, ejecuta el trabajo y mide la mayor pausa de la animación.
  Future<void> _prueba(
    String nombre,
    Future<void> Function(String texto) trabajo,
  ) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      _texto ??= await _descargar();
      // Un momento para que se pinte "ocupado" antes de empezar.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      _mayorPausa = 0;
      _ultimoFotograma = _reloj.elapsedMilliseconds;
      await trabajo(_texto!);
      // Dejamos pasar unos fotogramas para que la animación registre su hueco.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      Traza.anota('$nombre -> mayor pausa de la animación: $_mayorPausa ms');
    } catch (e) {
      Traza.anota('$nombre -> ERROR: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _medirRedYDecodificacion() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final texto = await _descargar();
      _texto = texto;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final reloj = Stopwatch()..start();
      final datos = decodificarAqui(texto);
      reloj.stop();
      Traza.anota('DECODIFICAR (hilo principal): ${reloj.elapsedMilliseconds} ms '
          'para ${(datos as List).length} elementos');
    } catch (e) {
      Traza.anota('medir -> ERROR: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enHiloPrincipal() => _prueba('Hilo principal', (texto) async {
        final reloj = Stopwatch()..start();
        decodificarAqui(texto);
        Traza.anota('jsonDecode en el hilo principal: ${reloj.elapsedMilliseconds} ms');
      });

  Future<void> _conIsolateRun() => _prueba('Isolate.run', (texto) async {
        if (kIsWeb) {
          Traza.anota('En la web no hay isolates: esta prueba es para Android');
          return;
        }
        final reloj = Stopwatch()..start();
        final datos = await decodificarEnIsolate(texto);
        Traza.anota('jsonDecode en Isolate.run: ${reloj.elapsedMilliseconds} ms '
            '(${(datos as List).length} elementos)');
      });

  Future<void> _conIsolateCancelable() => _prueba('Isolate cancelable', (texto) async {
        if (kIsWeb) {
          Traza.anota('En la web no hay isolates: esta prueba es para Android');
          return;
        }
        final decodificador = DecodificadorCancelable(++_contador);
        _cancelable = decodificador;
        final datos = await decodificador.decodificar(texto);
        if (datos == null) {
          Traza.anota('isolate cancelable: sin resultado (se canceló)');
        } else {
          Traza.anota('isolate cancelable: ${(datos as List).length} elementos');
        }
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bloque 1 · Esperar o calcular')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: RotationTransition(
                turns: _giro,
                child: const Icon(Icons.autorenew, size: 48),
              ),
            ),
            const SizedBox(height: 4),
            const Center(child: Text('Si el icono se para, la interfaz está congelada')),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: _ocupado ? null : _medirRedYDecodificacion,
                  child: const Text('1. Medir red y jsonDecode'),
                ),
                FilledButton(
                  onPressed: _ocupado ? null : _enHiloPrincipal,
                  child: const Text('2. Hilo principal'),
                ),
                FilledButton(
                  onPressed: _ocupado ? null : _conIsolateRun,
                  child: const Text('3. Isolate.run'),
                ),
                FilledButton(
                  onPressed: _ocupado ? null : _conIsolateCancelable,
                  child: const Text('4. Isolate cancelable'),
                ),
              ],
            ),
            const SizedBox(height: 8),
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
