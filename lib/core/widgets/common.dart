import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/widgets/logo_image.dart';

import 'package:cricket_app/app/config.dart';
import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Runs [action], showing any error as a snackbar. Returns true on success.
Future<bool> runSafely(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (error) {
    if (context.mounted) showMessage(context, _friendly(error));
    return false;
  }
}

String _friendly(Object error) {
  final text = error.toString();
  if (text.contains('permission-denied')) {
    return 'You do not have permission to do that.';
  }
  if (text.contains('unavailable') || text.contains('network')) {
    return 'No internet connection. Please try again.';
  }
  return text.replaceFirst(RegExp(r'^\w*(Exception|Error): '), '');
}

/// Shows a loading spinner, an error, or the data from a stream.
/// Shows a Riverpod stream provider: a spinner while loading, a friendly
/// message on error, otherwise [builder]. While new data loads, the last
/// data stays on screen.
class AsyncView<T> extends ConsumerWidget {
  const AsyncView({super.key, required this.provider, required this.builder});

  final ProviderListenable<AsyncValue<T>> provider;
  final Widget Function(BuildContext context, T data) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(provider)
        .when(
          data: (data) => builder(context, data),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_friendly(error), textAlign: TextAlign.center),
            ),
          ),
        );
  }
}

class StreamView<T> extends StatelessWidget {
  const StreamView({super.key, required this.stream, required this.builder});

  final Stream<T> stream;
  final Widget Function(BuildContext context, T data) builder;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<T>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_friendly(snap.error!), textAlign: TextAlign.center),
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return builder(context, snap.data as T);
      },
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.sports_cricket});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Coloured circle with a team's short name, used instead of a logo.
class TeamBadge extends StatelessWidget {
  const TeamBadge({
    super.key,
    required this.shortName,
    this.color,
    this.size = 40,
  });

  final String shortName;
  final int? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Color(color ?? 0xFF1E6F3E),
      child: Text(
        shortName.length > 3 ? shortName.substring(0, 3) : shortName,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: size * 0.3,
        ),
      ),
    );
  }
}

String roleLabel(PlayingRole role) => switch (role) {
  PlayingRole.batter => tr('Batter'),
  PlayingRole.bowler => tr('Bowler'),
  PlayingRole.allRounder => tr('All-rounder'),
  PlayingRole.wicketKeeper => tr('Wicket-keeper'),
};

/// The tournament sponsor's banner, shown on scorecards.
class SponsorBanner extends StatelessWidget {
  const SponsorBanner({
    super.key,
    required this.name,
    required this.text,
    this.logoId = '',
  });

  final String name;
  final String text;

  /// Logo id in `logos/`, or empty.
  final String logoId;

  @override
  Widget build(BuildContext context) {
    if (name.isEmpty && text.isEmpty && logoId.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          LogoImage(
            logoId,
            height: 40,
            width: 40,
            placeholder: Icon(
              Icons.campaign,
              color: scheme.onTertiaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: name.isEmpty ? '' : '$name  ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: text),
                ],
              ),
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// A Google AdMob banner. Shown on viewer screens only, never while scoring.
class BannerAdBox extends StatefulWidget {
  const BannerAdBox({super.key});

  @override
  State<BannerAdBox> createState() => _BannerAdBoxState();
}

class _BannerAdBoxState extends State<BannerAdBox> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _ad = BannerAd(
      adUnitId: AppConfig.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) => setState(() => _loaded = true),
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          _ad = null;
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}

String skillLabel(SkillLevel s) => switch (s) {
  SkillLevel.beginner => tr('Beginner'),
  SkillLevel.intermediate => tr('Intermediate'),
  SkillLevel.advanced => tr('Advanced'),
};

String ageGroupLabel(AgeGroup a) => switch (a) {
  AgeGroup.under14 => tr('Under 14'),
  AgeGroup.under16 => tr('Under 16'),
  AgeGroup.under18 => tr('Under 18'),
  AgeGroup.adult => tr('18 to 40'),
  AgeGroup.over40 => tr('Over 40'),
};

String formatLabel(CricketFormat f) => switch (f) {
  CricketFormat.tennisBall => tr('Tennis ball'),
  CricketFormat.leatherBall => tr('Leather ball'),
  CricketFormat.boxCricket => tr('Box cricket'),
  CricketFormat.t10 => 'T10',
  CricketFormat.t20 => 'T20',
  CricketFormat.longer => tr('Longer matches'),
};

/// Short weekday name; [weekday] is 1 (Monday) to 7 (Sunday).
String dayShortLabel(int weekday) =>
    tr(const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1]);

String daySlotLabel(DaySlot s) => switch (s) {
  DaySlot.morning => tr('Morning'),
  DaySlot.afternoon => tr('Afternoon'),
  DaySlot.evening => tr('Evening'),
  DaySlot.night => tr('Night'),
};

/// "Today", "Tomorrow" or a short date such as "Sat 27/12".
String dayLabel(DateTime d, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final diff = DateUtils.dateOnly(d).difference(today).inDays;
  if (diff == 0) return tr('Today');
  if (diff == 1) return tr('Tomorrow');
  return '${dayShortLabel(d.weekday)} ${d.day}/${d.month}';
}
