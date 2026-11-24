enum ProfileStatisticsStatus { initial, loading, success, failure }

class ProfileStatisticsState {
  const ProfileStatisticsState({
    this.status = ProfileStatisticsStatus.initial,
    this.countries = 0,
    this.cities = 0,
    this.trips = 0,
  });

  final ProfileStatisticsStatus status;

  final int countries;
  final int cities;
  final int trips;
}
