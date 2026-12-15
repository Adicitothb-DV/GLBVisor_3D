/// Archivo reciente: metadata minima y fecha de ultima apertura.
class RecentFile {
  const RecentFile({
    required this.uri,
    required this.name,
    this.sizeBytes,
    required this.lastOpenedMs,
    this.thumbnailPath,
  });

  final String uri;
  final String name;
  final int? sizeBytes;
  final int lastOpenedMs;
  final String? thumbnailPath;

  RecentFile copyWith({
    String? uri,
    String? name,
    int? sizeBytes,
    int? lastOpenedMs,
    String? thumbnailPath,
  }) {
    return RecentFile(
      uri: uri ?? this.uri,
      name: name ?? this.name,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      lastOpenedMs: lastOpenedMs ?? this.lastOpenedMs,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
    );
  }

  RecentFile withoutThumbnail() => RecentFile(
    uri: uri,
    name: name,
    sizeBytes: sizeBytes,
    lastOpenedMs: lastOpenedMs,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'uri': uri,
        'name': name,
        'sizeBytes': sizeBytes,
        'lastOpenedMs': lastOpenedMs,
        'thumbnailPath': thumbnailPath,
      };

  Map<String, dynamic> toMap() => toJson();

  factory RecentFile.fromJson(Map<String, dynamic> json) => RecentFile(
        uri: (json['uri'] as String?)?.trim() ?? '',
        name: (json['name'] as String?)?.trim().isNotEmpty == true
            ? (json['name'] as String).trim()
            : 'modelo.glb',
        sizeBytes: json['sizeBytes'] is num
            ? (json['sizeBytes'] as num).toInt()
            : null,
        lastOpenedMs: json['lastOpenedMs'] is num
            ? (json['lastOpenedMs'] as num).toInt()
            : 0,
        thumbnailPath: json['thumbnailPath'] as String?,
      );

  factory RecentFile.fromMap(Map<String, dynamic> map) => RecentFile.fromJson(map);

  static RecentFile? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      return RecentFile.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) {
    return other is RecentFile &&
        other.uri == uri &&
        other.name == name &&
        other.sizeBytes == sizeBytes &&
        other.lastOpenedMs == lastOpenedMs &&
        other.thumbnailPath == thumbnailPath;
  }

  @override
  int get hashCode => Object.hash(uri, name, sizeBytes, lastOpenedMs, thumbnailPath);
}