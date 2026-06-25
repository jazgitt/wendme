import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/initials.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/entities/match_status.dart';
import '../../domain/entities/rating.dart';
import '../../domain/entities/ride_match.dart';
import '../providers/rides_providers.dart';

/// Coordination — Connect screen (docs/specs.md §7). Layout follows
/// docs/prototype/wendme-prototype.html's `data-id="connect"` section: the
/// other party's name/verification badge, confirmed pickup point+time,
/// in-app chat, and a milestone timeline. The call icon is a deliberately
/// disabled affordance — masked/VoIP calling is out of scope for v1 (see
/// the header row below). After the match completes, shows a post-ride
/// rating prompt.
class ConnectScreen extends ConsumerWidget {
  const ConnectScreen({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matchAsync = ref.watch(watchMatchProvider(matchId));
    final sessionAsync = ref.watch(sessionProvider);

    return Scaffold(
      backgroundColor: AppColors.paper,
      // `.when()` on the full AsyncValue rather than `.value` + a null check
      // — the latter silently rendered a blank screen for "still loading"
      // and "errored" exactly like "signed out", instead of surfacing them.
      body: sessionAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text('Could not load session: $error', style: AppTextStyles.muted),
        ),
        data: (session) {
          if (session == null) return const SizedBox.shrink();
          return matchAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Text('Could not load match: $error', style: AppTextStyles.muted),
            ),
            data: (match) => _ConnectBody(match: match, currentMemberId: session.id),
          );
        },
      ),
    );
  }
}

class _ConnectBody extends ConsumerStatefulWidget {
  const _ConnectBody({required this.match, required this.currentMemberId});

  final RideMatch match;
  final String currentMemberId;

  @override
  ConsumerState<_ConnectBody> createState() => _ConnectBodyState();
}

class _ConnectBodyState extends ConsumerState<_ConnectBody> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _ratingSubmitted = false;
  bool _cancelling = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  bool get _isDriver => widget.match.driverId == widget.currentMemberId;
  String get _otherPartyId =>
      _isDriver ? widget.match.passengerId : widget.match.driverId;

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            matchId: widget.match.id,
            senderId: widget.currentMemberId,
            text: text,
          );
      _messageController.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _submitRating(int stars, String note) async {
    await ref.read(ratingRepositoryProvider).submitRating(
          Rating(
            id: 'rating-${DateTime.now().microsecondsSinceEpoch}',
            matchId: widget.match.id,
            raterId: widget.currentMemberId,
            rateeId: _otherPartyId,
            stars: stars,
            note: note.isEmpty ? null : note,
            createdAt: DateTime.now(),
          ),
        );
    if (mounted) setState(() => _ratingSubmitted = true);
  }

  /// Cancellation (docs/specs.md §7.1: either party may cancel a confirmed
  /// match before the ride completes). `MatchingRepository.cancelMatch` was
  /// implemented from the start but never reachable from any screen — this
  /// is the affordance that closes that gap.
  Future<void> _cancelMatch() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this ride?'),
        content: const Text('The other rider will be notified immediately.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep ride'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel ride'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _cancelling = true);
    try {
      await ref.read(matchingRepositoryProvider).cancelMatch(
            matchId: widget.match.id,
            cancelledBy: widget.currentMemberId,
          );
      if (mounted) context.go(AppRoutes.home);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not cancel: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: _OtherPartyHeader(match: match, isDriver: _isDriver),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children: [
                _ConfirmedPickupCard(match: match),
                const SizedBox(height: 16),
                if (match.status == MatchStatus.completed && !_ratingSubmitted)
                  _RatingPrompt(onSubmit: _submitRating)
                else ...[
                  _ChatSection(matchId: match.id, currentMemberId: widget.currentMemberId),
                  const SizedBox(height: 16),
                  _MilestoneTimeline(match: match),
                ],
                if (match.status == MatchStatus.confirmed) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: _cancelling ? null : _cancelMatch,
                      child: _cancelling
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Cancel ride'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
          if (match.status != MatchStatus.completed)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: const InputDecoration(hintText: 'Message…'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _sending ? null : _send,
                    child: const Text('Send'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _OtherPartyHeader extends ConsumerWidget {
  const _OtherPartyHeader({required this.match, required this.isDriver});

  final RideMatch match;
  final bool isDriver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final otherPartyId = isDriver ? match.passengerId : match.driverId;
    final name = ref.watch(memberNameProvider(otherPartyId)).valueOrNull ?? 'Your match';
    final initials = initialsFor(name);

    return Row(
      children: [
        IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back, color: AppColors.ink),
        ),
        CircleAvatar(
          radius: 19,
          backgroundColor: AppColors.inkSoft,
          child: Text(initials, style: AppTextStyles.tiny.copyWith(color: AppColors.white)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(name, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  const SizedBox(width: 5),
                  const Icon(Icons.verified, color: AppColors.signal, size: 14),
                ],
              ),
              Text(
                _statusLabel(match.status),
                style: AppTextStyles.tiny.copyWith(
                  color: AppColors.signalDeep,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        // Masked/VoIP calling (docs/specs.md §7) is out of scope for v1
        // — left as a disabled, non-functional affordance rather than
        // omitted entirely, so the header matches the prototype layout.
        const IconButton(
          onPressed: null,
          icon: Icon(Icons.call_outlined, color: AppColors.slate2),
        ),
      ],
    );
  }

  static String _statusLabel(MatchStatus status) {
    switch (status) {
      case MatchStatus.confirmed:
        return 'On the way';
      case MatchStatus.completed:
        return 'Ride completed';
      case MatchStatus.cancelled:
        return 'Cancelled';
      default:
        return 'Coordinating';
    }
  }
}

class _ConfirmedPickupCard extends StatelessWidget {
  const _ConfirmedPickupCard({required this.match});

  final RideMatch match;

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay.fromDateTime(match.pickupTime).format(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.signalTint,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: AppColors.successBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Confirmed pickup',
                  style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                Text('${match.pickupLabel} · $time', style: AppTextStyles.tiny),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Locked in',
              style: AppTextStyles.tiny.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatSection extends ConsumerWidget {
  const _ChatSection({required this.matchId, required this.currentMemberId});

  final String matchId;
  final String currentMemberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messagesAsync = ref.watch(chatMessagesProvider(matchId));

    return messagesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Text('Could not load chat: $error', style: AppTextStyles.muted),
      data: (messages) {
        if (messages.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('Say hello to coordinate pickup details.', style: AppTextStyles.muted),
          );
        }
        return Column(
          children: messages.map((m) => _ChatBubble(message: m, mine: m.senderId == currentMemberId)).toList(),
        );
      },
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: mine ? AppColors.ink : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: mine ? null : Border.all(color: AppColors.line),
        ),
        child: Text(
          message.text,
          style: AppTextStyles.body.copyWith(
            fontSize: 13.5,
            color: mine ? AppColors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

/// Milestone timeline (docs/specs.md §7: "request accepted -> driver en
/// route to pickup -> arrival") derived from the match's own timestamps —
/// deliberately simple/non-realtime per the task's "don't over-engineer"
/// guidance; "arrival" has no dedicated timestamp on RideMatch so it's only
/// marked done once status reaches completed.
class _MilestoneTimeline extends StatelessWidget {
  const _MilestoneTimeline({required this.match});

  final RideMatch match;

  @override
  Widget build(BuildContext context) {
    final accepted = match.confirmedAt;
    final completed = match.status == MatchStatus.completed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MilestoneRow(
          title: 'Request accepted',
          subtitle: accepted != null ? TimeOfDay.fromDateTime(accepted).format(context) : 'Pending',
          state: accepted != null ? _MilestoneState.done : _MilestoneState.upcoming,
        ),
        _MilestoneRow(
          title: 'Driver en route to pickup',
          subtitle: 'ETA ${TimeOfDay.fromDateTime(match.pickupTime).format(context)}',
          state: accepted == null
              ? _MilestoneState.upcoming
              : completed
                  ? _MilestoneState.done
                  : _MilestoneState.now,
        ),
        _MilestoneRow(
          title: 'Arrive at destination',
          subtitle: completed ? 'Completed' : '~',
          state: completed ? _MilestoneState.done : _MilestoneState.upcoming,
        ),
      ],
    );
  }
}

enum _MilestoneState { done, now, upcoming }

class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({required this.title, required this.subtitle, required this.state});

  final String title;
  final String subtitle;
  final _MilestoneState state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      _MilestoneState.done => AppColors.signal,
      _MilestoneState.now => AppColors.amber,
      _MilestoneState.upcoming => AppColors.line,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, fontSize: 13.5)),
              Text(subtitle, style: AppTextStyles.tiny),
            ],
          ),
        ],
      ),
    );
  }
}

class _RatingPrompt extends StatefulWidget {
  const _RatingPrompt({required this.onSubmit});

  final Future<void> Function(int stars, String note) onSubmit;

  @override
  State<_RatingPrompt> createState() => _RatingPromptState();
}

class _RatingPromptState extends State<_RatingPrompt> {
  int _stars = 5;
  final _noteController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await widget.onSubmit(_stars, _noteController.text.trim());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How was your ride?', style: AppTextStyles.h3),
          const SizedBox(height: 10),
          Row(
            children: List.generate(5, (i) {
              final filled = i < _stars;
              return IconButton(
                onPressed: () => setState(() => _stars = i + 1),
                icon: Icon(
                  filled ? Icons.star : Icons.star_border,
                  color: AppColors.amber,
                ),
              );
            }),
          ),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(hintText: 'Optional note'),
            maxLines: 2,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit rating'),
            ),
          ),
        ],
      ),
    );
  }
}
