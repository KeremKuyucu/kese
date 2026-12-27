/// The day [stored] stands for, at midnight of the current time zone.
///
/// Days are stored as the moment they began where the phone was at that time.
/// Read in a zone further west, that moment is still the evening before, so
/// the nearest midnight is the one that was meant.
DateTime calendarDay(DateTime stored) {
  final local = stored.toLocal();
  return DateTime(
    local.year,
    local.month,
    local.day + (local.hour >= 12 ? 1 : 0),
  );
}
