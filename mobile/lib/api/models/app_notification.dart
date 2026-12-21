// lib/api/models/app_notification.dart
// Model Notification Center ATK Mart sesuai kontrak JSON API Tahap 5.

class AppNotification {
  final int id;
  final String eventId;
  final String type;
  final String title;
  final String message;
  final Map<String, dynamic>? data;
  final bool isRead;
  final DateTime? readAt;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.eventId,
    required this.type,
    required this.title,
    required this.message,
    this.data,
    required this.isRead,
    this.readAt,
    this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    Map<String, dynamic>? parsedData;
    if (rawData is Map) {
      parsedData = rawData.map(
        (key, value) => MapEntry(key.toString(), value),
      );
    }

    final parsedReadAt = _parseDateTime(json['read_at']);
    final rawIsRead = json['is_read'];
    final resolvedIsRead = rawIsRead is bool
        ? rawIsRead
        : (parsedReadAt != null);

    return AppNotification(
      id: _parseInt(json['id']) ?? 0,
      eventId: (json['event_id'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      data: parsedData,
      isRead: resolvedIsRead,
      readAt: parsedReadAt,
      createdAt: _parseDateTime(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'event_id': eventId,
      'type': type,
      'title': title,
      'message': message,
      'data': data,
      'is_read': isRead,
      'read_at': readAt?.toIso8601String(),
      'created_at': createdAt?.toIso8601String(),
    };
  }

  AppNotification copyWith({
    int? id,
    String? eventId,
    String? type,
    String? title,
    String? message,
    Map<String, dynamic>? data,
    bool? isRead,
    DateTime? readAt,
    DateTime? createdAt,
  }) {
    return AppNotification(
      id: id ?? this.id,
      eventId: eventId ?? this.eventId,
      type: type ?? this.type,
      title: title ?? this.title,
      message: message ?? this.message,
      data: data ?? this.data,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  int? get pesananId {
    final val = _parseInt(data?['pesanan_id']);
    return (val != null && val > 0) ? val : null;
  }

  bool get hasValidOrderLink => pesananId != null;

  String? get nomorPesanan => _nonEmptyString(data?['nomor_pesanan']);

  String? get statusBaru => _nonEmptyString(data?['status_baru']) ??
      _nonEmptyString(data?['status']);

  String? get statusLama => _nonEmptyString(data?['status_lama']);

  int? get nominal => _parseInt(data?['nominal']) ?? _parseInt(data?['total']);

  String? get metodePembayaran => _nonEmptyString(data?['metode_pembayaran']);

  String? get catatan => _nonEmptyString(data?['catatan']);

  String? get recipientRole => _nonEmptyString(data?['recipient_role']);

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    final str = value.toString().trim();
    if (str.isEmpty) return null;
    return DateTime.tryParse(str);
  }

  static String? _nonEmptyString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }
}

class NotificationPage {
  final List<AppNotification> items;
  final int currentPage;
  final int perPage;
  final int total;
  final int lastPage;
  final bool hasMorePages;
  final bool fromCache;
  final DateTime? cachedAt;

  const NotificationPage({
    required this.items,
    required this.currentPage,
    required this.perPage,
    required this.total,
    required this.lastPage,
    required this.hasMorePages,
    this.fromCache = false,
    this.cachedAt,
  });

  factory NotificationPage.fromApiBody(
    Map<String, dynamic> body, {
    bool fromCache = false,
    DateTime? cachedAt,
  }) {
    final rawList = body['data'];
    final items = <AppNotification>[];
    if (rawList is List) {
      for (final entry in rawList) {
        if (entry is Map) {
          items.add(
            AppNotification.fromJson(
              entry.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
    }

    final currentPage = (body['current_page'] as num?)?.toInt() ?? 1;
    final perPage = (body['per_page'] as num?)?.toInt() ?? 15;
    final total = (body['total'] as num?)?.toInt() ?? items.length;
    final lastPage = (body['last_page'] as num?)?.toInt() ?? 1;
    final hasMorePages = body['has_more_pages'] is bool
        ? body['has_more_pages'] as bool
        : currentPage < lastPage;

    return NotificationPage(
      items: items,
      currentPage: currentPage,
      perPage: perPage,
      total: total,
      lastPage: lastPage,
      hasMorePages: hasMorePages,
      fromCache: fromCache,
      cachedAt: cachedAt,
    );
  }
}

class UnreadCountResult {
  final int unreadCount;
  final bool fromCache;
  final DateTime? cachedAt;

  const UnreadCountResult({
    required this.unreadCount,
    this.fromCache = false,
    this.cachedAt,
  });
}

class MarkAllReadResult {
  final int updatedCount;
  final int unreadCount;

  const MarkAllReadResult({
    required this.updatedCount,
    required this.unreadCount,
  });
}
