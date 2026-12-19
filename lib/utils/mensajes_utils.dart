import '../models/mensaje.dart';

// Tipos de función: se pasan como valores.
typedef FiltroMensaje = bool Function(Mensaje m);
typedef AlSeleccionar = void Function(Mensaje m);

// where: se queda con los mensajes que cumplen el criterio.
List<Mensaje> filtrar(List<Mensaje> lista, FiltroMensaje criterio) =>
    lista.where(criterio).toList();

// Closure: la función que devuelve "recuerda" el valor de autor.
FiltroMensaje deAutor(String autor) => (m) => m.autor == autor;

// fold: recorre la lista y va acumulando un mapa autor -> nº de mensajes.
Map<String, int> contarPorAutor(List<Mensaje> lista) =>
    lista.fold<Map<String, int>>({}, (acc, m) {
      acc[m.autor] = (acc[m.autor] ?? 0) + 1;
      return acc;
    });

// sort: más recientes primero, sobre una copia para no modificar la original.
List<Mensaje> ordenarPorFecha(List<Mensaje> lista) {
  final copia = [...lista];
  copia.sort((a, b) => b.fecha.compareTo(a.fecha));
  return copia;
}