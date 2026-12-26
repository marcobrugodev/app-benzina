import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'configurazione.dart';
import 'data/archivio_dati.dart';
import 'data/archivio_segnalazioni.dart';
import 'data/archivio_storico.dart';
import 'data/controllo_versione.dart';
import 'data/preferenze.dart';
import 'data/ricerca_indirizzi.dart';
import 'data/segnalazioni_firebase.dart';
import 'data/servizio_posizione.dart';
import 'data/servizio_pubblicita.dart';
import 'data/servizio_recensione.dart';
import 'data/servizio_widget.dart';
import 'ui/aggiornamento/aggiornamento_page.dart';
import 'ui/impostazioni/impostazioni_view_model.dart';
import 'ui/mappa/mappa_libre.dart';
import 'ui/mappa/mappa_page.dart';
import 'ui/mappa/mappa_view_model.dart';
import 'ui/mappa/vista_mappa.dart';
import 'ui/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferenze = await Preferenze.apri();
  final archivio = ArchivioDati(
    cartella: await getApplicationSupportDirectory(),
    copiaIniziale: () async {
      final d = await rootBundle.load('assets/dati_iniziali.bin');
      return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    },
    indirizzo: Configurazione.indirizzoDati,
  );
  runApp(
    AppBenzina(
      mappa: MappaViewModel(
        archivio: archivio,
        preferenze: preferenze,
        servizioPosizione: ServizioPosizione(),
        indirizzi: RicercaIndirizzi(),
        storico: switch (Configurazione.indirizzoDati) {
          final i? => ArchivioStorico(i),
          null => null,
        },
        widget: ServizioWidget(preferenze, Configurazione.indirizzoDati),
      ),
      impostazioni: ImpostazioniViewModel(preferenze),
      pubblicita: ServizioPubblicita(),
      segnalazioni: _segnalazioni(preferenze),
      recensione: Configurazione.pubblicata
          ? ServizioRecensione(preferenze)
          : null,
      versione: await _versione(preferenze),
    ),
  );
}

Future<ControlloVersione?> _versione(Preferenze preferenze) async {
  if (Configurazione.firebaseProgetto.isEmpty ||
      Configurazione.firebaseChiave.isEmpty) {
    return null;
  }
  final numero = int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
  if (numero == null) return null;
  return ControlloVersione(
    preferenze,
    progetto: Configurazione.firebaseProgetto,
    chiave: Configurazione.firebaseChiave,
    // Negli APK divisi per processore Flutter somma 1000, 2000 o 4000.
    versione: numero % 1000,
  );
}

ArchivioSegnalazioni? _segnalazioni(Preferenze preferenze) {
  if (Configurazione.segnalazioniDiProva) {
    return SegnalazioniDiProva(preferenze);
  }
  if (Configurazione.firebaseProgetto.isEmpty ||
      Configurazione.firebaseChiave.isEmpty) {
    return null;
  }
  return SegnalazioniFirebase(
    preferenze,
    progetto: Configurazione.firebaseProgetto,
    chiave: Configurazione.firebaseChiave,
  );
}

class AppBenzina extends StatelessWidget {
  const AppBenzina({
    super.key,
    required this.mappa,
    required this.impostazioni,
    required this.pubblicita,
    this.recensione,
    this.segnalazioni,
    this.versione,
    this.costruisciMappa = MappaLibre.new,
  });

  final MappaViewModel mappa;
  final ImpostazioniViewModel impostazioni;
  final ServizioPubblicita pubblicita;
  final ServizioRecensione? recensione;
  final ArchivioSegnalazioni? segnalazioni;
  final ControlloVersione? versione;
  final CostruttoreMappa costruisciMappa;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: impostazioni,
    builder: (context, pagina) => MaterialApp(
      title: 'CarburAuto',
      theme: creaTema(Brightness.light),
      darkTheme: creaTema(Brightness.dark),
      themeMode: switch (impostazioni.tema) {
        Tema.sistema => ThemeMode.system,
        Tema.chiaro => ThemeMode.light,
        Tema.scuro => ThemeMode.dark,
      },
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, pagine) => switch (versione) {
        final v? => AggiornamentoObbligatorio(
          controllo: v,
          apriStore: ServizioRecensione.apriStore,
          child: pagine!,
        ),
        null => pagine!,
      },
      home: pagina,
    ),
    child: MappaPage(
      viewModel: mappa,
      impostazioni: impostazioni,
      pubblicita: pubblicita,
      recensione: recensione,
      segnalazioni: segnalazioni,
      costruisciMappa: costruisciMappa,
    ),
  );
}
