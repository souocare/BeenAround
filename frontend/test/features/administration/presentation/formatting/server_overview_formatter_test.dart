import 'package:beenaround/features/administration/presentation/formatting/server_overview_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ServerOverviewFormatter.formatCount', () {
    test('formats unavailable count', () {
      expect(ServerOverviewFormatter.formatCount(null), 'Unavailable');
    });

    const cases = <int, String>{
      0: '0',
      1: '1',
      12: '12',
      123: '123',
      999: '999',
      1000: '1,000',
      1234: '1,234',
      10000: '10,000',
      123456: '123,456',
      1000000: '1,000,000',
      1234567890: '1,234,567,890',
    };

    for (final entry in cases.entries) {
      test('formats ${entry.key} as ${entry.value}', () {
        expect(ServerOverviewFormatter.formatCount(entry.key), entry.value);
      });
    }

    test('rejects negative counts', () {
      expect(
        () => ServerOverviewFormatter.formatCount(-1),
        throwsArgumentError,
      );
    });
  });

  group('ServerOverviewFormatter.formatUptime', () {
    test('formats unavailable uptime', () {
      expect(ServerOverviewFormatter.formatUptime(null), 'Unavailable');
    });

    const cases = <int, String>{
      0: '0s',
      1: '1s',
      45: '45s',
      59: '59s',
      60: '1m',
      61: '1m 1s',
      120: '2m',
      321: '5m 21s',
      3599: '59m 59s',
      3600: '1h',
      3601: '1h 1s',
      3660: '1h 1m',
      3661: '1h 1m 1s',
      7200: '2h',
      86399: '23h 59m 59s',
      86400: '1d',
      86401: '1d',
      86460: '1d 1m',
      90000: '1d 1h',
      90061: '1d 1h 1m',
      172800: '2d',
      604800: '7d',
      8640000: '100d',
    };

    for (final entry in cases.entries) {
      test('formats ${entry.key} seconds as ${entry.value}', () {
        expect(ServerOverviewFormatter.formatUptime(entry.key), entry.value);
      });
    }

    test('rejects negative uptime', () {
      expect(
        () => ServerOverviewFormatter.formatUptime(-1),
        throwsArgumentError,
      );
    });
  });

  group('ServerOverviewFormatter.formatDatabaseSize', () {
    test('formats unavailable database size', () {
      expect(ServerOverviewFormatter.formatDatabaseSize(null), 'Unavailable');
    });

    const cases = <int, String>{
      0: '0 B',
      1: '1 B',
      512: '512 B',
      1023: '1023 B',
      1024: '1 KiB',
      1536: '1.5 KiB',
      2048: '2 KiB',
      10240: '10 KiB',
      1048576: '1 MiB',
      1310720: '1.25 MiB',
      1572864: '1.5 MiB',
      51650560: '49.26 MiB',
      1073741824: '1 GiB',
      1610612736: '1.5 GiB',
      1099511627776: '1 TiB',
      1125899906842624: '1 PiB',
    };

    for (final entry in cases.entries) {
      test('formats ${entry.key} bytes as ${entry.value}', () {
        expect(
          ServerOverviewFormatter.formatDatabaseSize(entry.key),
          entry.value,
        );
      });
    }

    test('rounds fractional sizes to two decimal places', () {
      expect(ServerOverviewFormatter.formatDatabaseSize(1264), '1.23 KiB');
    });

    test('preserves significant trailing integer zeros', () {
      expect(ServerOverviewFormatter.formatDatabaseSize(102400), '100 KiB');
    });

    test('rejects negative database size', () {
      expect(
        () => ServerOverviewFormatter.formatDatabaseSize(-1),
        throwsArgumentError,
      );
    });
  });

  group('ServerOverviewFormatter.formatTimestamp', () {
    test('formats unavailable timestamp', () {
      expect(ServerOverviewFormatter.formatTimestamp(null), 'Unavailable');
    });

    test('formats a UTC administrative timestamp', () {
      final timestamp = DateTime.utc(2026, 11, 28, 13, 50, 2);

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '28 Nov 2026, 13:50:02 UTC',
      );
    });

    test('pads hours, minutes and seconds', () {
      final timestamp = DateTime.utc(2026, 1, 5, 1, 2, 3);

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '5 Jan 2026, 01:02:03 UTC',
      );
    });

    test('formats midnight', () {
      final timestamp = DateTime.utc(2026, 1, 1);

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '1 Jan 2026, 00:00:00 UTC',
      );
    });

    test('formats the last second of a day', () {
      final timestamp = DateTime.utc(2026, 12, 31, 23, 59, 59);

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '31 Dec 2026, 23:59:59 UTC',
      );
    });

    test('omits fractional seconds', () {
      final timestamp = DateTime.utc(2026, 11, 28, 13, 50, 2, 833, 288);

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '28 Nov 2026, 13:50:02 UTC',
      );
    });

    test('normalizes a positive timezone offset to UTC', () {
      final timestamp = DateTime.parse('2026-11-28T14:50:02+01:00');

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '28 Nov 2026, 13:50:02 UTC',
      );
    });

    test('normalizes a negative timezone offset to UTC', () {
      final timestamp = DateTime.parse('2026-11-28T08:50:02-05:00');

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '28 Nov 2026, 13:50:02 UTC',
      );
    });

    test('handles timezone conversion across a day boundary', () {
      final timestamp = DateTime.parse('2026-01-01T00:30:00+02:00');

      expect(
        ServerOverviewFormatter.formatTimestamp(timestamp),
        '31 Dec 2025, 22:30:00 UTC',
      );
    });

    test('formats local and UTC representations identically', () {
      final utc = DateTime.utc(2026, 11, 28, 13, 50, 2);

      expect(
        ServerOverviewFormatter.formatTimestamp(utc.toLocal()),
        ServerOverviewFormatter.formatTimestamp(utc),
      );
    });

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    for (var index = 0; index < months.length; index++) {
      final month = months[index];

      test('formats month $month', () {
        final timestamp = DateTime.utc(2026, index + 1, 15);

        expect(
          ServerOverviewFormatter.formatTimestamp(timestamp),
          '15 $month 2026, 00:00:00 UTC',
        );
      });
    }
  });

  group('ServerOverviewFormatter.formatRevisions', () {
    test('formats unavailable revisions', () {
      expect(ServerOverviewFormatter.formatRevisions(null), 'Unavailable');
    });

    test('distinguishes empty revisions from unavailable revisions', () {
      expect(ServerOverviewFormatter.formatRevisions([]), 'None');
    });

    test('formats a single revision', () {
      expect(
        ServerOverviewFormatter.formatRevisions(['b708dc362b9d']),
        'b708dc362b9d',
      );
    });

    test('formats multiple revisions on separate lines', () {
      expect(
        ServerOverviewFormatter.formatRevisions([
          'revision-a',
          'revision-b',
          'revision-c',
        ]),
        'revision-a\nrevision-b\nrevision-c',
      );
    });

    test('preserves the original revision order', () {
      expect(
        ServerOverviewFormatter.formatRevisions([
          'revision-c',
          'revision-a',
          'revision-b',
        ]),
        'revision-c\nrevision-a\nrevision-b',
      );
    });

    test('does not truncate long revision identifiers', () {
      const revision = '1234567890abcdef1234567890abcdef';

      expect(ServerOverviewFormatter.formatRevisions([revision]), revision);
    });

    test('does not modify the supplied revision list', () {
      final revisions = List<String>.unmodifiable(['revision-b', 'revision-a']);

      ServerOverviewFormatter.formatRevisions(revisions);

      expect(revisions, ['revision-b', 'revision-a']);
    });
  });
}
