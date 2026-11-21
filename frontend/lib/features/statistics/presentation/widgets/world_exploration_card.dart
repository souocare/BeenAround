import 'package:flutter/material.dart';

import '../../domain/statistics_overview.dart';

class WorldExplorationCard extends StatefulWidget {
  const WorldExplorationCard({required this.exploration, super.key});

  final StatisticsExploration exploration;

  @override
  State<WorldExplorationCard> createState() => _WorldExplorationCardState();
}

class _WorldExplorationCardState extends State<WorldExplorationCard> {
  late final PageController _pageController;

  int _selectedIndex = 0;

  static const _duration = Duration(milliseconds: 350);

  late List<_ExplorationRegion> _regions;

  @override
  void initState() {
    super.initState();

    _pageController = PageController();

    _regions = _buildRegions();
  }

  @override
  void didUpdateWidget(covariant WorldExplorationCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.exploration != widget.exploration) {
      final selectedName = _regions[_selectedIndex].name;

      _regions = _buildRegions();

      final nextIndex = _regions.indexWhere(
        (region) => region.name == selectedName,
      );

      final resolvedIndex = nextIndex >= 0 ? nextIndex : 0;

      _selectedIndex = resolvedIndex;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;

        _pageController.jumpToPage(resolvedIndex);
      });
    }
  }

  List<_ExplorationRegion> _buildRegions() {
    return [
      _ExplorationRegion(name: 'World', coverage: widget.exploration.world),

      for (final continent in widget.exploration.continents)
        _ExplorationRegion(name: continent.name, coverage: continent),
    ];
  }

  Future<void> _goToPage(int index) async {
    if (index < 0 || index >= _regions.length) return;

    if (!_pageController.hasClients) return;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (reduceMotion) {
      _pageController.jumpToPage(index);
      return;
    }

    await _pageController.animateToPage(
      index,
      duration: _duration,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: const Key('worldExplorationCard'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'WORLD EXPLORATION',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: colors.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 20),

          Row(
            children: [
              IconButton(
                key: const Key('explorationPrevious'),
                tooltip: 'Previous region',
                onPressed: _selectedIndex > 0
                    ? () => _goToPage(_selectedIndex - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),

              Expanded(
                child: Text(
                  _regions[_selectedIndex].name,
                  key: const Key('explorationRegionName'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              IconButton(
                key: const Key('explorationNext'),
                tooltip: 'Next region',
                onPressed: _selectedIndex < _regions.length - 1
                    ? () => _goToPage(_selectedIndex + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 260,
            child: PageView.builder(
              controller: _pageController,
              itemCount: _regions.length,
              onPageChanged: (index) {
                setState(() {
                  _selectedIndex = index;
                });
              },
              itemBuilder: (context, index) {
                return _ExplorationProgress(region: _regions[index]);
              },
            ),
          ),

          const SizedBox(height: 12),

          Center(
            child: Text(
              '${_selectedIndex + 1} / ${_regions.length}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExplorationRegion {
  const _ExplorationRegion({required this.name, required this.coverage});

  final String name;
  final GeographicCoverage coverage;
}

class _ExplorationProgress extends StatelessWidget {
  const _ExplorationProgress({required this.region});

  final _ExplorationRegion region;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final coverage = region.coverage;

    final progress = coverage.total > 0
        ? (coverage.explored / coverage.total).clamp(0.0, 1.0)
        : 0.0;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 190,
          height: 190,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: progress),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 550),
            curve: Curves.easeOutCubic,
            builder: (context, animatedProgress, _) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: animatedProgress,
                      strokeWidth: 10,
                      strokeCap: StrokeCap.round,
                      backgroundColor: colors.primary.withValues(alpha: 0.12),
                      color: colors.primary,
                    ),
                  ),

                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${coverage.explored}',
                        key: const Key('explorationVisitedCount'),
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.5,
                        ),
                      ),

                      Text(
                        'of ${coverage.total}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),

                      const SizedBox(height: 6),

                      Text(
                        '${coverage.percentage.toStringAsFixed(1)}%',
                        key: const Key('explorationPercentage'),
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

        const SizedBox(height: 16),

        Text(
          'Countries and territories explored',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
