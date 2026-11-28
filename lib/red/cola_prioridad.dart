import 'dart:async';
import 'dart:collection';
import 'package:http/http.dart' as http;
import 'api_pruebas.dart';
import 'traza.dart';

// De dónde viene una petición.
enum Origen { usuario, fondo }

class _Solicitud {
  final String id; // U1, U2... (usuario) o F1, F2... (sincronización de fondo)
  final Origen origen;
  final Stopwatch desdeQueSeEncolo = Stopwatch()..start();
  final Completer<void> terminada = Completer<void>();
  _Solicitud(this.id, this.origen);
}

// Cola con prioridad: las peticiones del usuario pasan por delante de las de
// sincronización de fondo.
//
// Regla anti-inanición: una petición de fondo que está esperando solo puede ser
// adelantada [maxAdelantos] veces seguidas. A la siguiente le toca a ella, aunque
// el usuario siga pidiendo. Sin esta regla, si el usuario no para de pedir, la
// sincronización de fondo no se ejecutaría nunca.
class ColaPrioridad {
  final int k; // cuántas peticiones a la vez como máximo
  final int maxAdelantos;
  final int ms; // retardo que se le pide a la función en cada petición
  final String prefijo; // para que los ids no se repitan entre ejecuciones

  ColaPrioridad({
    this.k = 1,
    this.maxAdelantos = 3,
    this.ms = 300,
    required this.prefijo,
  });

  final ListQueue<_Solicitud> _usuario = ListQueue<_Solicitud>();
  final ListQueue<_Solicitud> _fondo = ListQueue<_Solicitud>();
  int _enCurso = 0;
  int _adelantos = 0; // veces seguidas que el usuario ha adelantado al fondo
  int _numeroUsuario = 0;
  int _numeroFondo = 0;

  // Mete una petición en la cola. El Future se completa cuando termina.
  Future<void> pedir(Origen origen) {
    final id = origen == Origen.usuario
        ? 'U${++_numeroUsuario}'
        : 'F${++_numeroFondo}';
    final solicitud = _Solicitud(id, origen);
    (origen == Origen.usuario ? _usuario : _fondo).addLast(solicitud);
    Traza.anota('$id (${_nombre(origen)}) EN COLA '
        '[esperando: usuario=${_usuario.length}, fondo=${_fondo.length}]');
    _despachar();
    return solicitud.terminada.future;
  }

  // Mientras haya hueco (menos de K en curso) y alguien esperando, lanza la
  // siguiente que toque.
  void _despachar() {
    while (_enCurso < k && (_usuario.isNotEmpty || _fondo.isNotEmpty)) {
      _ejecutar(_elegir());
    }
  }

  // Aquí está la regla de prioridad.
  _Solicitud _elegir() {
    final hayUsuario = _usuario.isNotEmpty;
    final hayFondo = _fondo.isNotEmpty;
    if (hayUsuario && (!hayFondo || _adelantos < maxAdelantos)) {
      if (hayFondo) _adelantos++; // el usuario adelanta a una de fondo que espera
      return _usuario.removeFirst();
    }
    _adelantos = 0; // le toca al fondo
    return _fondo.removeFirst();
  }

  Future<void> _ejecutar(_Solicitud s) async {
    _enCurso++;
    Traza.anota('${s.id} (${_nombre(s.origen)}) EMPIEZA, esperó '
        '${s.desdeQueSeEncolo.elapsedMilliseconds} ms');
    try {
      final respuesta = await http.get(urlApi('/recurso', {
        'id': '$prefijo-${s.id}',
        'ms': '$ms',
      }));
      if (respuesta.statusCode != 200) {
        throw Exception('HTTP ${respuesta.statusCode}');
      }
      Traza.anota('${s.id} TERMINA, en total '
          '${s.desdeQueSeEncolo.elapsedMilliseconds} ms');
    } catch (e) {
      Traza.anota('${s.id} FALLA: $e');
    } finally {
      s.terminada.complete();
      _enCurso--;
      _despachar(); // hay un hueco libre: lanzar la siguiente
    }
  }

  static String _nombre(Origen o) => o == Origen.usuario ? 'usuario' : 'fondo';
}
