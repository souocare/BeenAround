/// Presentation formatting for Trip Insights values.
///
/// The backend is responsible for calculating and rounding
/// the averages. The frontend only removes unnecessary zeros.
class TripInsightsFormatter {
  const TripInsightsFormatter._();

  static String formatAverage(double value) {
    final formatted = value.toStringAsFixed(2);

    return formatted
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}
