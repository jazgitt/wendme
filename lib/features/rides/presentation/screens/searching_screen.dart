import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../providers/rides_providers.dart';

/// Passenger flow — searching/matching (docs/specs.md §5 step 5, §6.3 zero-
/// candidates UX). Layout follows docs/prototype/wendme-prototype.html's
/// `data-id="searching"` section: a dark, animated radar-style visual while
/// the backend compares active drivers. Per §6.3, zero candidates does NOT
/// dead-end the passenger — they can retry/widen rather than being stuck.
class SearchingScreen extends ConsumerStatefulWidget {
  const SearchingScreen({super.key});

  @override
  ConsumerState<SearchingScreen> createState() => _SearchingScreenState();
}

class _SearchingScreenState extends ConsumerState<SearchingScreen> {
  bool _loading = true;
  bool _searchedOnce = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runSearch());
  }

  Future<void> _runSearch() async {
    final search = ref.read(passengerSearchProvider);
    if (search == null) {
      // No search was set up (e.g. deep-link/back navigation) — bounce to
      // FindRideScreen rather than crash on a null search.
      if (mounted) context.go(AppRoutes.findRide);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final candidates =
          await ref.read(matchingRepositoryProvider).findCandidates(search);
      if (!mounted) return;
      ref.read(candidatesProvider.notifier).setCandidates(candidates);
      setState(() {
        _loading = false;
        _searchedOnce = true;
      });
      if (candidates.isNotEmpty) {
        context.push(AppRoutes.matchFound);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _searchedOnce = true;
        _error = 'Could not search for drivers: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidates = ref.watch(candidatesProvider);
    final zeroCandidates = _searchedOnce && !_loading && candidates.isEmpty;

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Stack(
        children: [
          const Positioned.fill(child: _RadarVisual()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, left: 8),
              child: IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back, color: AppColors.white),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.ink.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Matching',
                    style: AppTextStyles.eyebrow,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _error != null
                        ? 'Something went wrong'
                        : zeroCandidates
                            ? 'No trusted drivers\nright now'
                            : 'Finding the closest\ntrusted driver…',
                    style: AppTextStyles.h1.copyWith(color: AppColors.white),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error ??
                        (zeroCandidates
                            ? 'Stay here and we will keep searching in the background, or widen your time window and try again.'
                            : 'Comparing routes and pickup distance for active drivers nearby.'),
                    style: AppTextStyles.tiny.copyWith(color: const Color(0xFF9FB1C6)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  if (_loading)
                    const CircularProgressIndicator(color: AppColors.signal)
                  else if (zeroCandidates || _error != null)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _runSearch,
                        child: const Text('Search again'),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => context.push(AppRoutes.matchFound),
                        child: const Text('See match'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lightweight animated radar/pulse visual, standing in for the prototype's
/// SVG ping animation (`data-id="searching"`) using plain Flutter widgets.
class _RadarVisual extends StatefulWidget {
  const _RadarVisual();

  @override
  State<_RadarVisual> createState() => _RadarVisualState();
}

class _RadarVisualState extends State<_RadarVisual> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              for (final phase in [0.0, 0.5])
                _Pulse(progress: (_controller.value + phase) % 1.0),
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: AppColors.signal,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Pulse extends StatelessWidget {
  const _Pulse({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final size = 40 + progress * 220;
    final opacity = (1 - progress).clamp(0.0, 1.0) * 0.5;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.signal.withValues(alpha: opacity),
          width: 2,
        ),
      ),
    );
  }
}
