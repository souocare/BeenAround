import 'package:flutter/material.dart';

import '../../domain/statistics_overview.dart';

/// Horizontally swipeable geographic exploration carousel.
///
/// Displays World and continent-level coverage as individual cards.
///
/// The carousel supports:
/// - Infinite navigation in both directions.
/// - Partially visible neighboring cards.
/// - Animated scale and opacity transitions.
/// - Navigation buttons and swipe gestures.
/// - Reduced-motion accessibility preferences.
/// - Preservation of the selected region when data changes.
class WorldExplorationCard extends StatefulWidget {
  const WorldExplorationCard({required this.exploration, super.key});

  final StatisticsExploration exploration;

  @override
  State<WorldExplorationCard> createState() => _WorldExplorationCardState();
}

class _WorldExplorationCardState extends State<WorldExplorationCard> {
  static const _animationDuration = Duration(milliseconds: 380);
  static const _viewportFraction = 0.84;
  static const _initialCycle = 1000;

  late List<_ExplorationRegion> _regions;
  late final PageController _pageController;

  late int _currentPage;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();

    _regions = _buildRegions();

    _currentPage = _initialCycle * _regions.length;

    _pageController = PageController(
      initialPage: _currentPage,
      viewportFraction: _viewportFraction,
    );
  }

  List<_ExplorationRegion> _buildRegions() {
    return [
      _ExplorationRegion(name: 'World', coverage: widget.exploration.world),
      for (final continent in widget.exploration.continents)
        _ExplorationRegion(name: continent.name, coverage: continent),
    ];
  }

  int _regionIndex(int page) {
    return page % _regions.length;
  }

  @override
  void didUpdateWidget(covariant WorldExplorationCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.exploration == widget.exploration) {
      return;
    }

    // Preserve the selected region by name, rather than index.
    //
    // This avoids unexpectedly changing the selected continent
    // if the backend returns a different region ordering.
    final selectedName = _regions[_selectedIndex].name;

    _regions = _buildRegions();

    final nextIndex = _regions.indexWhere(
      (region) => region.name == selectedName,
    );

    _selectedIndex = nextIndex >= 0 ? nextIndex : 0;

    _currentPage = _initialCycle * _regions.length + _selectedIndex;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) {
        return;
      }

      _pageController.jumpToPage(_currentPage);
    });
  }

  Future<void> _goToPage(int page) async {
    if (!_pageController.hasClients) {
      return;
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (reduceMotion) {
      _pageController.jumpToPage(page);
      return;
    }

    await _pageController.animateToPage(
      page,
      duration: _animationDuration,
      curve: Curves.easeInOutCubic,
    );
  }

  void _handlePageChanged(int page) {
    if (!mounted) {
      return;
    }

    setState(() {
      _currentPage = page;
      _selectedIndex = _regionIndex(page);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 390,
          child: PageView.builder(
            key: const Key('worldExplorationCarousel'),
            controller: _pageController,
            padEnds: true,
            onPageChanged: _handlePageChanged,
            itemBuilder: (context, page) {
              final region = _regions[_regionIndex(page)];

              // IMPORTANT:
              //
              // PageView builds neighboring cards as well.
              // Only the currently selected card should expose
              // the Keys used to identify the active content.
              //
              // This prevents ambiguous widget finders and
              // accidental interaction with offscreen controls.
              final isSelected = page == _currentPage;

              return AnimatedBuilder(
                animation: _pageController,
                builder: (context, child) {
                  double distance = 0;

                  if (_pageController.hasClients &&
                      _pageController.position.hasContentDimensions) {
                    final currentPosition =
                        _pageController.page ?? _currentPage.toDouble();

                    distance = (page - currentPosition).abs().clamp(0.0, 1.0);
                  }

                  final scale = 1.0 - distance * 0.085;

                  final opacity = 1.0 - distance * 0.25;

                  return Transform.scale(
                    scale: scale,
                    child: Opacity(opacity: opacity, child: child),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: _ExplorationRegionCard(
                    region: region,
                    isSelected: isSelected,
                    onPrevious: () => _goToPage(_currentPage - 1),
                    onNext: () => _goToPage(_currentPage + 1),
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 12),

        // Current region indicator.
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_regions.length, (index) {
            final selected = index == _selectedIndex;

            return AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              width: selected ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary
                    : colors.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(6),
              ),
            );
          }),
        ),
      ],
    );
  }
}

/// A single geographic region and its exploration statistics.
class _ExplorationRegion {
  const _ExplorationRegion({required this.name, required this.coverage});

  final String name;
  final GeographicCoverage coverage;
}

/// Individual card presented inside the exploration carousel.
class _ExplorationRegionCard extends StatelessWidget {
  const _ExplorationRegionCard({
    required this.region,
    required this.isSelected,
    required this.onPrevious,
    required this.onNext,
  });

  final _ExplorationRegion region;

  final bool isSelected;

  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final coverage = region.coverage;

    final progress = coverage.total > 0
        ? (coverage.explored / coverage.total).clamp(0.0, 1.0)
        : 0.0;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Container(
      // Only the selected card receives the active-card Key.
      key: isSelected ? const Key('worldExplorationCard') : null,
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          // --------------------------------------------------
          // Card title
          // --------------------------------------------------
          Text(
            'WORLD EXPLORATION',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),

          const SizedBox(height: 12),

          // --------------------------------------------------
          // Region navigation
          // --------------------------------------------------
          Row(
            children: [
              IconButton(
                key: isSelected ? const Key('explorationPrevious') : null,
                tooltip: 'Previous region',
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left_rounded),
              ),

              Expanded(
                child: Text(
                  region.name,
                  key: isSelected ? const Key('explorationRegionName') : null,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              IconButton(
                key: isSelected ? const Key('explorationNext') : null,
                tooltip: 'Next region',
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // --------------------------------------------------
          // Exploration progress
          // --------------------------------------------------
          Expanded(
            child: Center(
              child: SizedBox(
                width: 156,
                height: 156,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: progress),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: value,
                            strokeWidth: 9,
                            strokeCap: StrokeCap.round,
                            backgroundColor: colors.primary.withValues(
                              alpha: 0.12,
                            ),
                            color: colors.primary,
                          ),
                        ),

                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${coverage.explored}',
                              key: isSelected
                                  ? const Key('explorationVisitedCount')
                                  : null,
                              style: theme.textTheme.displaySmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),

                            Text(
                              'of ${coverage.total}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),

                            const SizedBox(height: 5),

                            Text(
                              '${coverage.percentage.toStringAsFixed(1)}%',
                              key: isSelected
                                  ? const Key('explorationPercentage')
                                  : null,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          Text(
            'Countries and territories explored',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
