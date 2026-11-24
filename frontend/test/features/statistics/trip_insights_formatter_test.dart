import 'package:beenaround/features/statistics/presentation/widgets/trip_insights_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats zero without decimals', () {
    expect(TripInsightsFormatter.formatAverage(0.0), '0');
  });

  test('removes unnecessary decimal zeros', () {
    expect(TripInsightsFormatter.formatAverage(1.0), '1');

    expect(TripInsightsFormatter.formatAverage(1.5), '1.5');

    expect(TripInsightsFormatter.formatAverage(10.50), '10.5');
  });

  test('preserves two decimal places when needed', () {
    expect(TripInsightsFormatter.formatAverage(1.75), '1.75');

    expect(TripInsightsFormatter.formatAverage(2.25), '2.25');

    expect(TripInsightsFormatter.formatAverage(0.67), '0.67');
  });

  test('supports larger averages', () {
    expect(TripInsightsFormatter.formatAverage(125.25), '125.25');
  });
}
