/// Maps a Postgres check-constraint string value to its corresponding enum
/// constant by name, throwing a descriptive [ArgumentError] (rather than the
/// bare [StateError] `Iterable.firstWhere` would otherwise throw) if the
/// database ever contains a value the enum doesn't know about yet — e.g. a
/// migration adds a new status before the Dart enum catches up.
T enumFromName<T extends Enum>(List<T> values, String name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw ArgumentError('Unknown ${T.toString()} value: $name');
}
