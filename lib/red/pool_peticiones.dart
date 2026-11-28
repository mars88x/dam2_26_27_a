import 'package:http/http.dart' as http;

import 'api_pruebas.dart';
import 'traza.dart';

enum EstadoPeticion { enCola, enCurso, terminada, fallida }

class Peticion {
  final String id;
  final int retardo;
  final int fallosIniciales;

  EstadoPeticion estado = EstadoPeticion.enCola;
  int intentos = 0;

  Peticion({required this.id, this.retardo = 300, this.fallosIniciales = 0});
}

class PoolPeticiones {
  final int k;
  final int maxReintentos;

  PoolPeticiones({required this.k, this.maxReintentos = 3});

  Future<int> ejecutar(List<Peticion> peticiones) async {
    if (k < 1) {
      throw ArgumentError('K debe ser mayor que cero');
    }

    final reloj = Stopwatch()..start();
    int siguiente = 0;

    Traza.anota('POOL iniciado: K=$k');

    for (final peticion in peticiones) {
      peticion.estado = EstadoPeticion.enCola;
      peticion.intentos = 0;
      Traza.anota('${peticion.id}: en cola');
    }

    Future<void> trabajador(int numero) async {
      while (siguiente < peticiones.length) {
        final peticion = peticiones[siguiente++];
        await _procesar(peticion, numero);
      }
    }

    await Future.wait(List.generate(k, (i) => trabajador(i + 1)));

    reloj.stop();

    Traza.anota(
      'POOL terminado: K=$k, '
      'tiempo=${reloj.elapsedMilliseconds} ms',
    );

    return reloj.elapsedMilliseconds;
  }

  Future<void> _procesar(Peticion peticion, int trabajador) async {
    int espera = 500;

    for (int i = 0; i <= maxReintentos; i++) {
      peticion.intentos++;
      peticion.estado = EstadoPeticion.enCurso;

      Traza.anota(
        '${peticion.id}: en curso, '
        'trabajador=$trabajador, '
        'intento=${peticion.intentos}',
      );

      try {
        final respuesta = await http.get(
          urlApi('/recurso', {
            'id': peticion.id,
            'ms': peticion.retardo.toString(),
            'fallosIniciales': peticion.fallosIniciales.toString(),
          }),
        );

        if (respuesta.statusCode != 200) {
          throw Exception('HTTP ${respuesta.statusCode}');
        }

        peticion.estado = EstadoPeticion.terminada;
        Traza.anota('${peticion.id}: terminada');

        return;
      } catch (e) {
        peticion.estado = EstadoPeticion.fallida;
        Traza.anota('${peticion.id}: fallida ($e)');

        if (i < maxReintentos) {
          peticion.estado = EstadoPeticion.enCola;

          Traza.anota(
            '${peticion.id}: en cola, '
            'reintento en $espera ms',
          );

          await Future.delayed(Duration(milliseconds: espera));

          espera *= 2;
        }
      }
    }

    Traza.anota('${peticion.id}: fallo definitivo');
  }
}
