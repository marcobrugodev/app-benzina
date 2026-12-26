import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/controllo_versione.dart';
import '../tema.dart';

/// Mostra l'app, o al suo posto l'invito ad aggiornarla se è obbligatorio.
class AggiornamentoObbligatorio extends StatefulWidget {
  const AggiornamentoObbligatorio({
    super.key,
    required this.controllo,
    required this.apriStore,
    required this.child,
  });

  final ControlloVersione controllo;
  final Future<void> Function() apriStore;
  final Widget child;

  @override
  State<AggiornamentoObbligatorio> createState() =>
      _AggiornamentoObbligatorioState();
}

class _AggiornamentoObbligatorioState extends State<AggiornamentoObbligatorio>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.controllo.controlla());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.controllo.controlla());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controllo,
    // Al posto dell'app, non sopra: un annuncio coperto è vietato da AdMob.
    builder: (context, app) => widget.controllo.daAggiornare
        ? AggiornamentoPage(apriStore: widget.apriStore)
        : app!,
    child: widget.child,
  );
}

class AggiornamentoPage extends StatefulWidget {
  const AggiornamentoPage({super.key, required this.apriStore});

  final Future<void> Function() apriStore;

  @override
  State<AggiornamentoPage> createState() => _AggiornamentoPageState();
}

class _AggiornamentoPageState extends State<AggiornamentoPage> {
  bool _nonAperto = false;

  Future<void> _aggiorna() async {
    var errore = false;
    try {
      await widget.apriStore();
    } on Object {
      errore = true;
    }
    if (mounted) setState(() => _nonAperto = errore);
  }

  @override
  Widget build(BuildContext context) {
    final colori = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: giallo,
                    child: Icon(
                      Icons.local_gas_station,
                      size: 52,
                      color: inchiostro,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Aggiorna CarburAuto',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'Per continuare serve la nuova versione. '
                  'I tuoi preferiti e i tuoi veicoli restano al loro posto.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    color: colori.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: _aggiorna,
                  child: const Text('Aggiorna'),
                ),
                if (_nonAperto) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Non riesco ad aprire lo store. '
                    'Aprilo tu e cerca CarburAuto.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
