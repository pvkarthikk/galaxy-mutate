import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_catalog.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('WeaponCatalog', () {
    test('defines all 10 weapons with 2 archetypes per element', () {
      expect(WeaponCatalog.all, hasLength(10));
      expect(
        WeaponCatalog.all.map((w) => w.id).toSet(),
        equals(WeaponId.values.toSet()),
      );

      for (final element in ElementType.values) {
        final weapons = WeaponCatalog.byElement(element);
        expect(
          weapons,
          hasLength(2),
          reason: 'Expected 2 weapons for $element',
        );
        for (final weapon in weapons) {
          expect(weapon.statusTag, equals(defaultStatusTagFor(element)));
        }
      }
    });

    test('every weapon has monotonic Lv.1-Lv.5 damage and valid metadata', () {
      for (final weapon in WeaponCatalog.all) {
        expect(weapon.displayName, isNotEmpty);
        expect(weapon.shortCode.length, equals(2));
        expect(weapon.description, isNotEmpty);
        expect(weapon.levels, hasLength(5));

        for (var i = 0; i < 5; i++) {
          final stats = weapon.levels[i];
          expect(stats.level, equals(i + 1));
          expect(stats.damage, greaterThan(0));
          expect(stats.fireIntervalSeconds, greaterThan(0));
          expect(stats.range, greaterThan(0));
          expect(stats.critChance, inInclusiveRange(0.0, 1.0));
          expect(stats.critMultiplier, greaterThan(1.0));
          expect(stats.statusDurationSeconds, greaterThan(0));
          expect(stats.projectileCount, greaterThanOrEqualTo(1));

          if (i > 0) {
            final prev = weapon.levels[i - 1];
            expect(stats.damage, greaterThan(prev.damage));
            expect(
              stats.fireIntervalSeconds,
              lessThanOrEqualTo(prev.fireIntervalSeconds),
            );
          }
        }

        expect(weapon.statsForLevel(0).level, equals(1));
        expect(weapon.statsForLevel(99).level, equals(5));
      }
    });
  });
}
