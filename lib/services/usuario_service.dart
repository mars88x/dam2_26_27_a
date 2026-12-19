import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UsuarioException implements Exception {
  final String mensaje;
  UsuarioException(this.mensaje);
  @override
  String toString() => mensaje;
}

class UsuarioService {
  // Lee el nombre de usuario ya reservado (lo escribe solo el servidor).
  Future<String?> obtenerActual() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final doc =
    await FirebaseFirestore.instance.collection('perfiles').doc(uid).get();
    return doc.data()?['usuario'] as String?;
  }

  // Llama a la función del servidor, que decide si el nombre está libre.
  Future<String> reservar(String nombre) async {
    try {
      final llamada = FirebaseFunctions.instance.httpsCallable(
        'reservar_nombre',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      );
      final r = await llamada.call({'nombre': nombre});
      return (r.data as Map)['usuario'] as String;
    } on FirebaseFunctionsException catch (e) {
      switch (e.code) {
        case 'already-exists':
        case 'invalid-argument':
          throw UsuarioException(e.message ?? 'Nombre no válido');
        case 'unavailable':
          throw UsuarioException(
              'Mucha competencia por ese nombre, inténtalo de nuevo');
        case 'unauthenticated':
          throw UsuarioException('Tienes que iniciar sesión');
        default:
          throw UsuarioException('No se pudo reservar el nombre');
      }
    }
  }
}