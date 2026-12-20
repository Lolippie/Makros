import 'package:drift/native.dart';
import 'package:makros_application/makros_application.dart';
import 'package:makros_data/makros_data.dart';
import 'package:makros_models/models.dart';
import 'package:makros_nutrition/makros_nutrition.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 20);
  late MakrosDatabase db;
  late ProfileService service;

  UserProfile profile({double height = 170, String? firstName}) => UserProfile(
    userId: 'u1',
    birthDate: DateTime.utc(1995, 5, 4),
    height: height,
    gender: Gender.female,
    activityLevel: ActivityLevel.moderatelyActive,
    firstName: firstName,
    createdAt: at,
    updatedAt: at,
  );

  setUp(() {
    db = MakrosDatabase(NativeDatabase.memory());
    service = ProfileService(profiles: ProfileRepository(db, clock: () => at));
  });
  tearDown(() => db.close());

  test(
    'création : rien à proposer ; taille changée : recalcul proposé',
    () async {
      expect(
        (await service.updateProfile(profile())).shouldSuggestRecalculation,
        isFalse,
      );
      final renamed = await service.updateProfile(profile(firstName: 'Alex'));
      expect(renamed.shouldSuggestRecalculation, isFalse);
      final taller = await service.updateProfile(profile(height: 172));
      expect(taller.changes, {ProfileField.height});
      expect((await ProfileRepository(db).profile('u1'))!.height, 172);
    },
  );
}
