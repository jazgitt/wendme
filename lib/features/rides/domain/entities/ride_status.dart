/// Lifecycle of a driver-published ride. See docs/specs.md §6.4.
enum RideStatus {
  draft,
  live,
  full,
  completed,
  cancelled,
}
