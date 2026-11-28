import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'traza.dart';

// Las tres formas de decodificar el JSON que se usan en el bloque 1.

// 1) En el hilo principal: mientras dura, la interfaz no se pinta.
Object? decodificarAqui(String texto) => jsonDecode(texto);

// 2) En un isolate con Isolate.run. Es una función de primer nivel y la función
// anónima solo captura "texto", que es un String y se puede copiar al otro
// isolate. Si la hubiera escrito dentro de la pantalla, podría arrastrar el
// State entero, que no se puede copiar.
Future<Object?> decodificarEnIsolate(String texto) {
  return Isolate.run(() => jsonDecode(texto));
}

// 3) En un isolate que controlo yo con Isolate.spawn, para poder matarlo cuando
// se cierra la pantalla y demostrar que termina y que no deja puertos abiertos.
class DecodificadorCancelable {
  // Contadores globales: si todo se cierra bien, los dos vuelven a 0.
  static int isolatesVivos = 0;
  static int puertosAbiertos = 0;

  final int id;
  DecodificadorCancelable(this.id);

  Isolate? _isolate;
  bool _cerrado = false;
  final ReceivePort _resultado = ReceivePort(); // por aquí vuelve el resultado
  final ReceivePort _salida = ReceivePort(); // por aquí avisa el isolate al morir
  final Completer<Object?> _fin = Completer<Object?>();

  Future<Object?> decodificar(String texto) async {
    puertosAbiertos += 2;
    isolatesVivos++;
    Traza.anota('isolate #$id lanzado '
        '(vivos=$isolatesVivos, puertos abiertos=$puertosAbiertos)');

    _resultado.listen((mensaje) {
      if (!_fin.isCompleted) _fin.complete(mensaje);
    });
    _salida.listen((_) => _alTerminar());

    _isolate = await Isolate.spawn(
      _entrada,
      [texto, _resultado.sendPort],
      onExit: _salida.sendPort,
    );
    // Si la pantalla se cerró mientras se estaba lanzando, lo matamos ya.
    if (_cerrado) _isolate!.kill(priority: Isolate.immediate);
    return _fin.future;
  }

  // Se llama desde dispose() de la pantalla.
  void cerrar() {
    if (_cerrado) return;
    _cerrado = true;
    Traza.anota('isolate #$id: pantalla cerrada, pido que se mate');
    _isolate?.kill(priority: Isolate.immediate);
  }

  // Llega aquí tanto si el isolate acaba solo como si lo matamos.
  void _alTerminar() {
    _resultado.close();
    _salida.close();
    puertosAbiertos -= 2;
    isolatesVivos--;
    if (!_fin.isCompleted) _fin.complete(null);
    Traza.anota('isolate #$id terminado, puertos cerrados '
        '(vivos=$isolatesVivos, puertos abiertos=$puertosAbiertos)');
  }
}

// Lo que hace el isolate: decodificar y devolver el resultado por el puerto.
void _entrada(List<Object> argumentos) {
  final texto = argumentos[0] as String;
  final puerto = argumentos[1] as SendPort;
  puerto.send(jsonDecode(texto));
}
