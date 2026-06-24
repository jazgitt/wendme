/// Lifecycle of a single passenger↔driver match. See docs/specs.md §6.4, §7.
enum MatchStatus {
  requested,
  accepted,
  declined,
  confirmed,
  completed,
  cancelled,
}
