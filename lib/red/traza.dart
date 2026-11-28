import 'package:flutter/foundation.dart';

// Registro de todo lo que pasa en el laboratorio de red (actividad AI2).
// Cada línea lleva la hora con milisegundos, para poder leer el orden en que
// ocurrieron las cosas. Sale por la consola y también por la pantalla.
class Traza {
  static final List<String> lineas = [];

  // La pantalla escucha este contador para repintar el registro.
  static final ValueNotifier<int> cambios = ValueNotifier<int>(0);

  static void anota(String texto) {
    // De "2026-11-28T13:05:09.123" nos quedamos con "13:05:09.123".
    final hora = DateTime.now().toIso8601String().substring(11, 23);
    final linea = '[$hora] $texto';
    lineas.add(linea);
    debugPrint(linea);
    cambios.value++;
  }

  static void limpiar() {
    lineas.clear();
    cambios.value++;
  }

  static String comoTexto() => lineas.join('\n');
}
