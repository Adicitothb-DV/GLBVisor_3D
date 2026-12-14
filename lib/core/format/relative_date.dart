/// Fecha relativa en espanol, sin paquetes de intl.
///
/// Ejemplos: "ahora", "hace 5 min", "hace 2 h", "ayer", "12 dic".
String formatRelativeDate(
  int? lastOpenedMs, {
  DateTime? now,
}) {
  if (lastOpenedMs == null) return '—';
  final DateTime opened = DateTime.fromMillisecondsSinceEpoch(lastOpenedMs);
  final DateTime current = now ?? DateTime.now();
  final Duration diff = current.difference(opened);

  if (diff.isNegative) return 'ahora';

  // Ayer: el dia calendario anterior, aunque aun no hayan pasado 24 horas.
  final DateTime openedDay = DateTime(opened.year, opened.month, opened.day);
  final DateTime currentDay = DateTime(current.year, current.month, current.day);
  if (currentDay.difference(openedDay).inDays == 1) return 'ayer';

  if (diff.inMinutes < 1) return 'ahora';
  if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
  if (diff.inHours < 24 && diff.inDays == 0) return 'hace ${diff.inHours} h';

  return '${opened.day} ${_monthAbbrev(opened.month)}';
}

String formatRelativeTime(int? lastOpenedMs, {DateTime? now}) =>
    formatRelativeDate(lastOpenedMs, now: now);

String relativeDate(int? lastOpenedMs, {DateTime? now}) =>
    formatRelativeDate(lastOpenedMs, now: now);

String relativeTime(int? lastOpenedMs, {DateTime? now}) =>
    formatRelativeDate(lastOpenedMs, now: now);

String _monthAbbrev(int month) {
  const List<String> months = <String>[
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];
  if (month < 1 || month > 12) return '';
  return months[month - 1];
}
