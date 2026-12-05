const _bulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// 2026-10-02 -> "2 Okt 2026"
String formatDate(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

final _allowedAnnouncementRoute = RegExp(r'^/pengumuman/[A-Za-z0-9_-]+$');

/// Payload data FCM -> rute tujuan yang valid (allowlist).
String routeFromMessage(Map<String, dynamic> data) {
  final raw = data['route']?.toString().trim();
  if (raw == null || raw.isEmpty) return '/';
  final candidate = raw.startsWith('/') ? raw : '/$raw';
  if (candidate == '/' || _allowedAnnouncementRoute.hasMatch(candidate)) {
    return candidate;
  }
  return '/';
}

/// Buang prefix "Exception: " agar UI hanya menerima pesan ramah.
String errorMessage(Object error) {
  final text = error.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}