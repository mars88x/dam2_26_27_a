import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/mensaje.dart';

// Claves globales para navegar y mostrar avisos sin tener un BuildContext.
final navegadorGlobal = GlobalKey<NavigatorState>();
final mensajeroGlobal = GlobalKey<ScaffoldMessengerState>();

class NotificacionesService {
  NotificacionesService._();
  static final instancia = NotificacionesService._();

  final _fcm = FirebaseMessaging.instance;
  bool _iniciado = false;

  // Se llama al entrar en la pantalla principal. No pide permiso: solo engancha
  // los avisos y, si el permiso ya estaba concedido, registra el token.
  Future<void> iniciar() async {
    if (kIsWeb || _iniciado) return;
    _iniciado = true;
    final ajustes = await _fcm.getNotificationSettings();
    if (ajustes.authorizationStatus == AuthorizationStatus.authorized) {
      await _registrarToken();
    }
    _fcm.onTokenRefresh.listen(_guardarToken); // el token cambia a veces
    FirebaseMessaging.onMessage.listen(_enPrimerPlano); // app abierta
    FirebaseMessaging.onMessageOpenedApp.listen(_abrir); // pulsada en segundo plano
    final inicial = await _fcm.getInitialMessage(); // pulsada con la app cerrada
    if (inicial != null) await _abrir(inicial);
  }

  // Se llama cuando el usuario pulsa "Activar notificaciones".
  Future<bool> pedirPermiso() async {
    if (kIsWeb) return false;
    final r = await _fcm.requestPermission();
    final ok = r.authorizationStatus == AuthorizationStatus.authorized;
    if (ok) await _registrarToken();
    return ok;
  }

  Future<void> _registrarToken() async {
    final token = await _fcm.getToken();
    if (token != null) await _guardarToken(token);
  }

  Future<void> _guardarToken(String token) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final perfil = FirebaseFirestore.instance
        .collection('perfiles')
        .doc(uid);

    await perfil.collection('privado').doc('fcm').set({
      'fcmToken': token,
    }, SetOptions(merge: true));

    await perfil.update({
      'fcmToken': FieldValue.delete(),
    });
  }

  void _enPrimerPlano(RemoteMessage m) {
    final n = m.notification;
    mensajeroGlobal.currentState?.showSnackBar(SnackBar(
      content: Text(n == null ? 'Mensaje nuevo' : '${n.title}: ${n.body}'),
      action: SnackBarAction(label: 'Ver', onPressed: () => _abrir(m)),
    ));
  }

  // Abre el detalle del mensaje al que se refiere la notificación.
  Future<void> _abrir(RemoteMessage m) async {
    final id = m.data['mensajeId'];
    if (id is! String) return;
    final doc = await FirebaseFirestore.instance
        .collection('mensajes')
        .doc(id)
        .withConverter<Mensaje>(
      fromFirestore: Mensaje.fromFirestore,
      toFirestore: (x, _) => x.toFirestore(),
    )
        .get();
    final mensaje = doc.data();
    if (mensaje == null) return;
    navegadorGlobal.currentState?.pushNamed('/detalle', arguments: mensaje);
  }
}