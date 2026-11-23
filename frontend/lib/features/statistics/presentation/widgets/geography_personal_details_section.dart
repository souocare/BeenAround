import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/geography_personal_details_cubit.dart';
import '../../application/geography_personal_details_state.dart';
import '../../domain/geography_personal_details.dart';
import '../../domain/statistics_repository.dart';

import 'geography_residences_card.dart';
import 'geography_wishlist_card.dart';

/// Loads residence and global wishlist statistics independently
/// from Geography Overview, Rankings and Milestones.
class GeographyPersonalDetailsSection extends StatelessWidget {
  const GeographyPersonalDetailsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => GeographyPersonalDetailsCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _GeographyPersonalDetailsContent(),
    );
  }
}

class _GeographyPersonalDetailsContent extends StatelessWidget {
  const _GeographyPersonalDetailsContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<
      GeographyPersonalDetailsCubit,
      GeographyPersonalDetailsState
    >(
      builder: (context, state) {
        if (state.isLoading && state.details == null) {
          return const AppLoadingState(
            message: 'Loading personal geography details...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message:
                state.errorMessage ??
                'Unable to load geographic personal details.',
            onRetry: context.read<GeographyPersonalDetailsCubit>().refresh,
          );
        }

        final details = state.details;

        if (details == null) {
          return const AppLoadingState(
            message: 'Loading personal geography details...',
          );
        }

        return _PersonalDetailsContent(details: details);
      },
    );
  }
}

class _PersonalDetailsContent extends StatelessWidget {
  const _PersonalDetailsContent({required this.details});

  final GeographyPersonalDetails details;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GeographyResidencesCard(residences: details.residences),

        const SizedBox(height: 36),

        GeographyWishlistCard(wishlist: details.wishlist),
      ],
    );
  }
}
