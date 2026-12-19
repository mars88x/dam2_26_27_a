import 'package:flutter/material.dart';

import '../models/mensaje.dart';
import '../utils/mensajes_utils.dart';

class ListaMensajes extends StatelessWidget {
  final List<Mensaje> mensajes;
  final AlSeleccionar onSeleccionar;

  const ListaMensajes({
    super.key,
    required this.mensajes,
    required this.onSeleccionar,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: mensajes
          .map((m) => ListTile(
        title: Text(m.texto),
        subtitle: Text(m.autor),
        onTap: () => onSeleccionar(m),
      ))
          .toList(),
    );
  }
}