import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/pago_service.dart';

class PagoScreen extends StatefulWidget {
  const PagoScreen({super.key});
  @override
  State<PagoScreen> createState() => _PagoScreenState();
}

class _PagoScreenState extends State<PagoScreen> {
  final _pagos = PagoService();
  bool _cargando = false;

  Future<void> _pagar() async {
    setState(() => _cargando = true);
    try {
      await _pagos.pagar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se pudo iniciar el pago')));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Donación')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dona 5 € a Messend (pago de prueba).'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _cargando ? null : _pagar,
              child: Text(_cargando ? 'Abriendo…' : 'Pagar con tarjeta'),
            ),
            const SizedBox(height: 24),
            const Text('Tus pedidos (solo aparecen cuando el servidor confirma el pago):'),
            Expanded(
              child: StreamBuilder(
                stream: _pagos.misPedidos(uid),
                builder: (context, snap) {
                  final docs = snap.data?.docs ?? [];
                  if (docs.isEmpty) return const Text('Todavía no hay pagos confirmados.');
                  return ListView(
                    children: [
                      for (final d in docs)
                        ListTile(
                          leading: const Icon(Icons.check_circle),
                          title: Text('${(d.data()['importe'] as int) / 100} € – ${d.data()['estado']}'),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}