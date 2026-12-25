import 'package:app_benzina/data/preferenze.dart';
import 'package:app_benzina/data/servizio_recensione.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime ora;
  late int chieste;
  late ServizioRecensione servizio;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ora = DateTime(2026, 1, 1, 9);
    chieste = 0;
    servizio = ServizioRecensione(
      await Preferenze.apri(),
      adesso: () => ora,
      chiedi: () async => chieste++,
    );
  });

  void passano(int giorni) => ora = ora.add(Duration(days: giorni));

  test('mai prima della quinta apertura', () async {
    for (var i = 0; i < 4; i++) {
      servizio.apertura();
      passano(2);
      await servizio.forseChiedi();
    }
    expect(chieste, 0);
    servizio.apertura();
    await servizio.forseChiedi();
    expect(chieste, 1);
  });

  test('mai nei primi giorni, anche con tante aperture', () async {
    for (var i = 0; i < 20; i++) {
      servizio.apertura();
    }
    passano(2);
    await servizio.forseChiedi();
    expect(chieste, 0);
    passano(1);
    await servizio.forseChiedi();
    expect(chieste, 1);
  });

  test('non insiste: ogni 120 giorni e al massimo tre volte', () async {
    for (var i = 0; i < 5; i++) {
      servizio.apertura();
    }
    passano(3);
    await servizio.forseChiedi();
    passano(119);
    await servizio.forseChiedi();
    expect(chieste, 1);
    for (var i = 0; i < 6; i++) {
      passano(120);
      await servizio.forseChiedi();
    }
    expect(chieste, 3);
  });

  test('un ritorno veloce non conta come apertura', () async {
    servizio.apertura();
    for (var i = 0; i < 10; i++) {
      servizio.uscita();
      ora = ora.add(const Duration(minutes: 5));
      servizio.ritorno();
    }
    passano(5);
    expect(servizio.eMomento, isFalse);
    for (var i = 0; i < 4; i++) {
      servizio.uscita();
      ora = ora.add(const Duration(hours: 1));
      servizio.ritorno();
    }
    expect(servizio.eMomento, isTrue);
  });
}
