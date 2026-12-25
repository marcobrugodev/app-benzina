import 'package:material_ui/material_ui.dart';

import '../../domain/formati.dart';
import '../../domain/segnalazioni.dart';
import '../scelte.dart';
import '../tema.dart';
import 'segnalazioni_view_model.dart';

IconData _icona(Problema p) => switch (p) {
  Problema.prezzo => Icons.sell,
  Problema.chiusa => Icons.lock_clock,
  Problema.senzaCarburante => Icons.water_drop_outlined,
  Problema.disuso => Icons.block,
};

/// Quello che altri hanno segnalato su questo distributore.
class AvvisiSegnalazioni extends StatelessWidget {
  const AvvisiSegnalazioni(this.viewModel, {super.key});

  final SegnalazioniViewModel viewModel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: viewModel,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in viewModel.avvisi)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _riga(context, a),
          ),
      ],
    ),
  );

  Widget _riga(BuildContext context, Avviso a) {
    final colori = Theme.of(context).colorScheme;
    // Una voce sola resta discreta; se confermata salta all'occhio.
    final davanti = a.confermato ? inchiostro : colori.onSurface;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: a.confermato ? giallo : colori.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(_icona(a.problema), color: davanti),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.confermato ? a.problema.titolo : '${a.problema.titolo}?',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: davanti,
                    ),
                  ),
                  Text(
                    '${switch ((a.mio, a.persone)) {
                      (true, 1) => 'Segnalato da te',
                      (true, 2) => 'Segnalato da te e un\'altra persona',
                      (true, final n) => 'Segnalato da te e altre ${n - 1} persone',
                      (false, 1) => 'Segnalato da 1 persona',
                      (false, final n) => 'Segnalato da $n persone',
                    }}, ${testoTempoFa(viewModel.adesso().difference(a.ultima))}',
                    style: TextStyle(fontSize: 14, color: davanti),
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: davanti,
              minimumSize: const Size(48, 48),
              textStyle: const TextStyle(
                fontFamily: carattere,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
              ),
            ),
            onPressed: viewModel.invioInCorso
                ? null
                : () => _invia(
                    context,
                    a.mio ? viewModel.annulla : () => viewModel.segnala(null),
                    a.mio ? 'Segnalazione annullata.' : _grazie(viewModel),
                  ),
            child: Text(a.mio ? 'Annulla' : 'È a posto'),
          ),
        ],
      ),
    );
  }
}

class TastoSegnala extends StatelessWidget {
  const TastoSegnala(this.viewModel, {super.key});

  final SegnalazioniViewModel viewModel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: viewModel,
    builder: (context, _) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.only(right: 12),
          textStyle: const TextStyle(
            fontFamily: carattere,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: viewModel.invioInCorso ? null : () => _scegli(context),
        icon: const Icon(Icons.flag_outlined),
        label: Text(viewModel.invioInCorso ? 'Invio…' : 'Segnala un problema'),
      ),
    ),
  );

  Future<void> _scegli(BuildContext context) async {
    final p = await scegliDaElenco<Problema?>(context, 'Che cosa non va?', {
      for (final p in Problema.values) p.scelta: p,
    }, viewModel.avvisi.where((a) => a.mio).firstOrNull?.problema);
    if (p == null || !context.mounted) return;
    final pannello = Scrollable.maybeOf(context)?.position;
    await _invia(context, () => viewModel.segnala(p), _grazie(viewModel));
    // L'avviso appena fatto sta in cima.
    if (context.mounted && viewModel.avvisi.any((a) => a.mio)) {
      await pannello?.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }
}

String _grazie(SegnalazioniViewModel vm) => vm.archivio.diProva
    ? 'Segnalazione di prova: resta su questo telefono.'
    : 'Grazie! Così aiuti chi passa dopo di te.';

Future<void> _invia(
  BuildContext context,
  Future<EsitoInvio> Function() azione,
  String fatto,
) async {
  final messaggi = ScaffoldMessenger.of(context);
  final esito = await azione();
  messaggi
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(switch (esito) {
          EsitoInvio.inviata => fatto,
          EsitoInvio.lontano =>
            'Puoi segnalare solo quando sei vicino al distributore.',
          EsitoInvio.senzaPosizione =>
            'Serve la posizione precisa: controlla che sia accesa e riprova.',
          EsitoInvio.errore => 'Non inviata. Controlla la connessione.',
        }),
      ),
    );
}
