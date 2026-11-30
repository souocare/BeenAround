import 'package:beenaround/features/administration/domain/instance_settings_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InstanceSettingsValidator', () {
    group('normalizeName', () {
      test('preserves an already normalized name', () {
        expect(
          InstanceSettingsValidator.normalizeName('BeenAround'),
          'BeenAround',
        );
      });

      test('removes surrounding whitespace', () {
        expect(
          InstanceSettingsValidator.normalizeName(' \t BeenAround \n '),
          'BeenAround',
        );
      });

      test('preserves internal whitespace', () {
        expect(
          InstanceSettingsValidator.normalizeName('Our  Travel History'),
          'Our  Travel History',
        );
      });

      test('preserves Unicode characters', () {
        expect(
          InstanceSettingsValidator.normalizeName(' Viagens 🌍 日本 '),
          'Viagens 🌍 日本',
        );
      });

      test('normalizes an empty name', () {
        expect(InstanceSettingsValidator.normalizeName(''), isEmpty);
      });

      test('normalizes a whitespace-only name', () {
        expect(InstanceSettingsValidator.normalizeName(' \t\r\n '), isEmpty);
      });

      test('preserves zero-width spaces', () {
        expect(
          InstanceSettingsValidator.normalizeName('\u200BBeenAround\u200B'),
          '\u200BBeenAround\u200B',
        );
      });

      test('preserves the Unicode byte order mark', () {
        expect(
          InstanceSettingsValidator.normalizeName('\uFEFFBeenAround\uFEFF'),
          '\uFEFFBeenAround\uFEFF',
        );
      });

      const whitespaceCharacters = <int>[
        0x0009,
        0x000A,
        0x000B,
        0x000C,
        0x000D,
        0x001C,
        0x001D,
        0x001E,
        0x001F,
        0x0020,
        0x0085,
        0x00A0,
        0x1680,
        0x2000,
        0x2001,
        0x2002,
        0x2003,
        0x2004,
        0x2005,
        0x2006,
        0x2007,
        0x2008,
        0x2009,
        0x200A,
        0x2028,
        0x2029,
        0x202F,
        0x205F,
        0x3000,
      ];

      for (final codePoint in whitespaceCharacters) {
        final character = String.fromCharCode(codePoint);
        final label = codePoint.toRadixString(16).padLeft(4, '0');

        test('strips Python whitespace U+$label', () {
          expect(
            InstanceSettingsValidator.normalizeName(
              '${character}BeenAround$character',
            ),
            'BeenAround',
          );
        });
      }
    });

    group('validateName', () {
      test('accepts a valid name', () {
        expect(InstanceSettingsValidator.validateName('BeenAround'), isNull);
      });

      test('accepts surrounding whitespace', () {
        expect(InstanceSettingsValidator.validateName(' BeenAround '), isNull);
      });

      test('accepts a single character', () {
        expect(InstanceSettingsValidator.validateName('A'), isNull);
      });

      test('rejects an empty name', () {
        expect(
          InstanceSettingsValidator.validateName(''),
          'Instance name is required.',
        );
      });

      test('rejects a whitespace-only name', () {
        expect(
          InstanceSettingsValidator.validateName(' \t\r\n '),
          'Instance name is required.',
        );
      });

      test('accepts exactly 100 characters', () {
        expect(InstanceSettingsValidator.validateName('a' * 100), isNull);
      });

      test('rejects more than 100 characters', () {
        expect(
          InstanceSettingsValidator.validateName('a' * 101),
          'Instance name cannot exceed 100 characters.',
        );
      });

      test('applies the length limit after normalization', () {
        expect(
          InstanceSettingsValidator.validateName(' ${'a' * 100} '),
          isNull,
        );
      });

      test('counts Unicode code points instead of UTF-16 units', () {
        final value = '🌍' * 100;

        expect(value.length, 200);
        expect(value.runes.length, 100);

        expect(InstanceSettingsValidator.validateName(value), isNull);
      });

      test('rejects 101 supplementary Unicode characters', () {
        expect(
          InstanceSettingsValidator.validateName('🌍' * 101),
          'Instance name cannot exceed 100 characters.',
        );
      });

      test('counts combining characters as separate code points', () {
        final value = 'e\u0301' * 50;

        expect(value.runes.length, 100);

        expect(InstanceSettingsValidator.validateName(value), isNull);

        expect(
          InstanceSettingsValidator.validateName('${value}a'),
          'Instance name cannot exceed 100 characters.',
        );
      });

      test('accepts multilingual text', () {
        expect(InstanceSettingsValidator.validateName('Viagens 日本 🌍'), isNull);
      });

      const lineBoundaries = <int>[
        0x000A,
        0x000B,
        0x000C,
        0x000D,
        0x001C,
        0x001D,
        0x001E,
        0x0085,
        0x2028,
        0x2029,
      ];

      for (final codePoint in lineBoundaries) {
        final character = String.fromCharCode(codePoint);
        final label = codePoint.toRadixString(16).padLeft(4, '0');

        test('rejects internal line boundary U+$label', () {
          expect(
            InstanceSettingsValidator.validateName(
              'Travel${character}Together',
            ),
            'Instance name must be a single line.',
          );
        });
      }

      test('rejects internal CRLF', () {
        expect(
          InstanceSettingsValidator.validateName('Travel\r\nTogether'),
          'Instance name must be a single line.',
        );
      });

      const controlCharacters = <int>[
        0x0000,
        0x0001,
        0x0008,
        0x0009,
        0x001B,
        0x001F,
        0x007F,
        0x0080,
        0x009F,
      ];

      for (final codePoint in controlCharacters) {
        final character = String.fromCharCode(codePoint);
        final label = codePoint.toRadixString(16).padLeft(4, '0');

        test('rejects internal control character U+$label', () {
          expect(
            InstanceSettingsValidator.validateName(
              'Travel${character}Together',
            ),
            'Instance name cannot contain control characters.',
          );
        });
      }

      test('rejects a non-whitespace control character at the start', () {
        expect(
          InstanceSettingsValidator.validateName('\u0000BeenAround'),
          'Instance name cannot contain control characters.',
        );
      });

      test('rejects a non-whitespace control character at the end', () {
        expect(
          InstanceSettingsValidator.validateName('BeenAround\u0000'),
          'Instance name cannot contain control characters.',
        );
      });

      test('accepts Unicode formatting characters', () {
        expect(
          InstanceSettingsValidator.validateName('Travel\u200DTogether'),
          isNull,
        );
      });
    });

    group('normalizeDescription', () {
      test('preserves null', () {
        expect(InstanceSettingsValidator.normalizeDescription(null), isNull);
      });

      test('converts an empty description to null', () {
        expect(InstanceSettingsValidator.normalizeDescription(''), isNull);
      });

      test('converts whitespace-only descriptions to null', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(' \t\r\n '),
          isNull,
        );
      });

      test('converts Unicode whitespace-only descriptions to null', () {
        expect(
          InstanceSettingsValidator.normalizeDescription('\u00A0\u3000'),
          isNull,
        );
      });

      test('preserves normalized text', () {
        expect(
          InstanceSettingsValidator.normalizeDescription('Our travel history.'),
          'Our travel history.',
        );
      });

      test('removes surrounding whitespace', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(
            '  Our travel history. \n',
          ),
          'Our travel history.',
        );
      });

      test('normalizes Windows line endings', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(
            'First line\r\nSecond line',
          ),
          'First line\nSecond line',
        );
      });

      test('normalizes legacy line endings', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(
            'First line\rSecond line',
          ),
          'First line\nSecond line',
        );
      });

      test('normalizes mixed line endings', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(
            'First\r\nSecond\rThird\nFourth',
          ),
          'First\nSecond\nThird\nFourth',
        );
      });

      test('preserves internal blank lines and tabs', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(
            'First\n\nSecond\tThird',
          ),
          'First\n\nSecond\tThird',
        );
      });

      test('preserves Unicode text', () {
        expect(
          InstanceSettingsValidator.normalizeDescription(' Viagens 🌍 日本 '),
          'Viagens 🌍 日本',
        );
      });

      test('normalization is idempotent', () {
        final normalized = InstanceSettingsValidator.normalizeDescription(
          ' First\r\nSecond\rThird ',
        );

        expect(
          InstanceSettingsValidator.normalizeDescription(normalized),
          normalized,
        );
      });
    });

    group('validateDescription', () {
      test('accepts null', () {
        expect(InstanceSettingsValidator.validateDescription(null), isNull);
      });

      test('accepts an empty description', () {
        expect(InstanceSettingsValidator.validateDescription(''), isNull);
      });

      test('accepts whitespace-only descriptions', () {
        expect(
          InstanceSettingsValidator.validateDescription(' \t\r\n '),
          isNull,
        );
      });

      test('accepts exactly 500 characters', () {
        expect(
          InstanceSettingsValidator.validateDescription('a' * 500),
          isNull,
        );
      });

      test('rejects more than 500 characters', () {
        expect(
          InstanceSettingsValidator.validateDescription('a' * 501),
          'Instance description cannot exceed 500 characters.',
        );
      });

      test('applies the length limit after trimming', () {
        expect(
          InstanceSettingsValidator.validateDescription(' ${'a' * 500} '),
          isNull,
        );
      });

      test('applies the length limit after line ending normalization', () {
        final value = '${'a' * 498}\r\nb';

        expect(value.length, 501);

        expect(InstanceSettingsValidator.validateDescription(value), isNull);
      });

      test('accepts exactly 500 supplementary Unicode characters', () {
        expect(
          InstanceSettingsValidator.validateDescription('🌍' * 500),
          isNull,
        );
      });

      test('rejects 501 supplementary Unicode characters', () {
        expect(
          InstanceSettingsValidator.validateDescription('🌍' * 501),
          'Instance description cannot exceed 500 characters.',
        );
      });

      test('accepts multiline text', () {
        expect(
          InstanceSettingsValidator.validateDescription(
            'First line\nSecond line',
          ),
          isNull,
        );
      });

      test('accepts internal tabs', () {
        expect(
          InstanceSettingsValidator.validateDescription('First\tSecond'),
          isNull,
        );
      });

      test('accepts normalized CRLF', () {
        expect(
          InstanceSettingsValidator.validateDescription('First\r\nSecond'),
          isNull,
        );
      });

      test('accepts normalized CR', () {
        expect(
          InstanceSettingsValidator.validateDescription('First\rSecond'),
          isNull,
        );
      });

      test('accepts Unicode line and paragraph separators', () {
        expect(
          InstanceSettingsValidator.validateDescription(
            'First\u2028Second\u2029Third',
          ),
          isNull,
        );
      });

      const unsupportedControls = <int>[
        0x0000,
        0x0001,
        0x0008,
        0x000B,
        0x000C,
        0x001B,
        0x001C,
        0x001D,
        0x001E,
        0x001F,
        0x007F,
        0x0080,
        0x0085,
        0x009F,
      ];

      for (final codePoint in unsupportedControls) {
        final character = String.fromCharCode(codePoint);
        final label = codePoint.toRadixString(16).padLeft(4, '0');

        test('rejects unsupported internal control U+$label', () {
          expect(
            InstanceSettingsValidator.validateDescription(
              'First${character}Second',
            ),
            'Instance description cannot contain '
            'unsupported control characters.',
          );
        });
      }

      test('rejects non-whitespace control characters at boundaries', () {
        expect(
          InstanceSettingsValidator.validateDescription('\u0000Travel'),
          isNotNull,
        );

        expect(
          InstanceSettingsValidator.validateDescription('Travel\u0000'),
          isNotNull,
        );
      });

      test('accepts Unicode formatting characters', () {
        expect(
          InstanceSettingsValidator.validateDescription('Travel\u200DTogether'),
          isNull,
        );
      });
    });
  });
}
