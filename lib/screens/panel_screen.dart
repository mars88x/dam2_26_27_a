import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/mensaje.dart';
import '../services/clima_service.dart';
import '../utils/mensajes_utils.dart';
import '../widgets/lista_mensajes.dart';

class PanelScreen extends StatefulWidget {
  const PanelScreen({super.key});

  @override
  State<PanelScreen> createState() => _PanelScreenState();
}

class _PanelScreenState extends State<PanelScreen> {
  final _mensajes =
  FirebaseFirestore.instance.collection('mensajes').withConverter<Mensaje>(
    fromFirestore: Mensaje.fromFirestore,
    toFirestore: (m, _) => m.toFirestore(),
  );
  late Future<Clima?> _clima;
  String? _autor;

  @override
  void initState() {
    super.initState();
    _clima = ClimaService().obtener();
  }

  void _recargar() => setState(() => _clima = ClimaService().obtener());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Panel')),
      body: Column(
        children: [
          _tarjetaClima(),
          const Divider(),
          Expanded(child: _listaMensajes()),
        ],
      ),
    );
  }

  Widget _tarjetaClima() {
    return FutureBuilder<Clima?>(
      future: _clima,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text('No se pudo cargar el tiempo: ${snap.error}'),
            trailing: TextButton(
              onPressed: _recargar,
              child: const Text('Reintentar'),
            ),
          );
        }
        final clima = snap.data;
        if (clima == null) {
          return const ListTile(title: Text('Sin datos del tiempo ahora mismo'));
        }
        return ListTile(
          leading: const Icon(Icons.thermostat),
          title: Text('Madrid: ${clima.temperatura.toStringAsFixed(1)} °C'),
          subtitle: Text('Viento ${clima.viento.toStringAsFixed(0)} km/h'),
        );
      },
    );
  }

  Widget _listaMensajes() {
    return StreamBuilder<QuerySnapshot<Mensaje>>(
      stream: _mensajes.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final todos = snap.data!.docs.map((d) => d.data()).toList();
        if (todos.isEmpty) return const Center(child: Text('No hay mensajes'));

        final porAutor = contarPorAutor(todos);
        final visibles = ordenarPorFecha(
          _autor == null ? todos : filtrar(todos, deAutor(_autor!)),
        );

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: DropdownButton<String?>(
                value: _autor,
                isExpanded: true,
                hint: const Text('Filtrar por autor'),
                items: [
                  const DropdownMenuItem<String?>(
                      value: null, child: Text('Todos')),
                  ...porAutor.entries.map((e) => DropdownMenuItem<String?>(
                      value: e.key, child: Text('${e.key} (${e.value})'))),
                ],
                onChanged: (v) => setState(() => _autor = v),
              ),
            ),
            Expanded(
              child: ListaMensajes(
                mensajes: visibles,
                onSeleccionar: (m) => ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(m.texto))),
              ),
            ),
          ],
        );
      },
    );
  }
}