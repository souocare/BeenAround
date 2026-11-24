import 'package:flutter_bloc/flutter_bloc.dart';

import '../../statistics/domain/statistics_repository.dart';
import 'profile_statistics_state.dart';

class ProfileStatisticsCubit extends Cubit<ProfileStatisticsState> {
  ProfileStatisticsCubit({required StatisticsRepository repository})
    : _repository = repository,
      super(const ProfileStatisticsState());

  final StatisticsRepository _repository;

  int _loadGeneration = 0;

  Future<void> load() async {
    if (isClosed) return;

    final generation = ++_loadGeneration;

    emit(const ProfileStatisticsState(status: ProfileStatisticsStatus.loading));

    try {
      final overview = await _repository.getOverview();

      if (isClosed || generation != _loadGeneration) return;

      emit(
        ProfileStatisticsState(
          status: ProfileStatisticsStatus.success,
          countries: overview.summary.countries,
          cities: overview.summary.cities,
          trips: overview.summary.trips,
        ),
      );
    } catch (_) {
      if (isClosed || generation != _loadGeneration) return;

      emit(
        const ProfileStatisticsState(status: ProfileStatisticsStatus.failure),
      );
    }
  }
}
