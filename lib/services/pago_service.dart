import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';

class PagoService {
  Future<void> pagar() async {
    final r = await FirebaseFunctions.instance.httpsCallable('crear_pago').call();
    final url = Uri.parse((r.data as Map)['url'] as String);
    final abierto = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!abierto) throw Exception('No se pudo abrir la página de pago');
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> misPedidos(String uid) =>
      FirebaseFirestore.instance
          .collection('pedidos')
          .where('uid', isEqualTo: uid)
          .snapshots();
}