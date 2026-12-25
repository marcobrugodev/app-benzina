import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'configurazione.dart';
import 'data/archivio_dati.dart';
import 'data/preferenze.dart';
import 'data/servizio_posizione.dart';
import 'data/servizio_pubblicita.dart';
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
      ),
      impostazioni: ImpostazioniViewModel(preferenze),
      pubblicita: ServizioPubblicita(),
    ),
  );
}

class AppBenzina extends StatelessWidget {
  const AppBenzina({
    super.key,
    required this.mappa,
    required this.impostazioni,
    required this.pubblicita,
    this.costruisciMappa = MappaLibre.new,
  });

  final MappaViewModel mappa;
  final ImpostazioniViewModel impostazioni;
  final ServizioPubblicita pubblicita;
  final CostruttoreMappa costruisciMappa;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: impostazioni,
    builder: (context, pagina) => MaterialApp(
      title: 'App Benzina',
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
      home: pagina,
    ),
    child: MappaPage(
      viewModel: mappa,
      impostazioni: impostazioni,
      pubblicita: pubblicita,
      costruisciMappa: costruisciMappa,
    ),
  );
}
