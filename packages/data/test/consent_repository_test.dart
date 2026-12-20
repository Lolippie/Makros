import 'package:drift/native.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 9);
  late MakrosDatabase db;
  late ConsentRepository repo;

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    repo = ConsentRepository(db, clock: () => now);
  });
  tearDown(() => db.close());

  Consent consent(int version, DateTime at) => Consent(
    userId: 'u1',
    kind: ConsentKind.medicalDisclaimer,
    textVersion: version,
    acceptedAt: at,
  );

  test(
    'accord : aller-retour, puis remplacé par une nouvelle version',
    () async {
      expect(await repo.consent('u1', ConsentKind.medicalDisclaimer), isNull);
      await repo.record(consent(1, DateTime.utc(2026, 12, 1)));
      await repo.record(consent(2, now));
      final read = (await repo.consent('u1', ConsentKind.medicalDisclaimer))!;
      expect(read.textVersion, 2);
      expect(read.acceptedAt, now);
      final row = await db.select(db.userConsents).getSingle();
      expect(row.version, 2);
      expect(await repo.consent('u2', ConsentKind.medicalDisclaimer), isNull);
    },
  );

  test('version de texte invalide refusée', () {
    expect(() => consent(0, now), throwsArgumentError);
  });
}
