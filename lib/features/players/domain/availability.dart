/// Part of the day a player is free, or a match is planned. Stored by name.
enum DaySlot { morning, afternoon, evening, night }

/// One free slot in a player's usual week, for example Saturday morning.
///
/// Stored on `players/{id}.availability` as a list of keys such as
/// `sat_morning`, so Step 16's search can match a day with `array-contains`.
class WeeklySlot {
  const WeeklySlot(this.weekday, this.slot);

  /// 1 is Monday, 7 is Sunday (as [DateTime.weekday]).
  final int weekday;
  final DaySlot slot;

  static const dayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

  /// The most slots a week can have (7 days times 4 parts of the day).
  static int get maxSlots => 7 * DaySlot.values.length;

  String get key => '${dayKeys[weekday - 1]}_${slot.name}';

  static WeeklySlot? fromKey(String key) {
    final parts = key.split('_');
    if (parts.length != 2) return null;
    final day = dayKeys.indexOf(parts[0]);
    final slot = DaySlot.values.asNameMap()[parts[1]];
    if (day < 0 || slot == null) return null;
    return WeeklySlot(day + 1, slot);
  }

  /// Reads stored keys, dropping unknown ones and repeats, in week order.
  static List<WeeklySlot> parseAll(Iterable<String> keys) {
    final seen = <String>{};
    final result = <WeeklySlot>[
      for (final k in keys)
        if (seen.add(k)) ?fromKey(k),
    ];
    result.sort(
      (a, b) => a.weekday != b.weekday
          ? a.weekday - b.weekday
          : a.slot.index - b.slot.index,
    );
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is WeeklySlot && other.weekday == weekday && other.slot == slot;

  @override
  int get hashCode => Object.hash(weekday, slot);
}
