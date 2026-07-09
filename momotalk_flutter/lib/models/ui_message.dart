import 'dart:convert';

/// UI消息包装类
/// 从QML/JS移植到Flutter的过渡方案
/// 包装Map<String, dynamic>，提供类型安全的访问方式
/// 
/// 新的消息结构设计：
/// {
///   "type": "message",
///   "reply": {
///     "messageId": "uuid",
///     "preview": "被引用消息的前 N 个字"
///   },
///   "mentions": [
///     {
///       "userId": "uuid",
///       "name": "Alice"
///     }
///   ],
///   "body": "这是一条普通文本消息"
/// }
class UiMessage {
  final Map<String, dynamic> raw;

  UiMessage(this.raw);

  /// 从Map创建UiMessage
  factory UiMessage.fromMap(Map<String, dynamic> map) {
    return UiMessage(map);
  }

  /// 消息ID
  String get msgId => raw['msgId'] ?? '';

  /// 发送中状态
  bool get sending => raw['sending'] == true;

  /// 发送失败状态
  bool get failed => raw['failed'] == true;

  /// 是否已编辑
  bool get edited => raw['edited'] == true;

  /// 已读时间
  String get readAt => raw['readAt'] ?? '';

  /// 是否已读
  bool get read => raw['read'] == true;

  /// 文件URL列表
  List<String> get files {
    final data = raw['files'];
    if (data == null) return [];
    if (data is List) return data.map((e) => e.toString()).toList();
    return [];
  }

  /// 文件MIME列表
  List<String> get mimes {
    final data = raw['mimes'];
    if (data == null) return [];
    if (data is List) return data.map((e) => e.toString()).toList();
    return [];
  }

  /// 文件名列表
  List<String> get names {
    final data = raw['names'];
    if (data == null) return [];
    if (data is List) return data.map((e) => e.toString()).toList();
    return [];
  }

  bool get isFileMessage => files.isNotEmpty;

  /// 从服务器消息创建UiMessage
  factory UiMessage.fromServerMessage(Map<String, dynamic> serverMessage) {
    // 将服务器UTC时间转为本地时间
    String localTime(String? t) {
      if (t == null || t.isEmpty) return '';
      try {
        return DateTime.parse(t).toLocal().toIso8601String();
      } catch (_) {
        return t;
      }
    }
    final serverTime = localTime(serverMessage['time'] as String?);
    final serverCreated = localTime(serverMessage['createdAt'] as String?);
    // 优先使用已解析的body字段（在_handleNewMessage和_loadHistory中已经解析过）
    final body = serverMessage['body'];
    
    // 如果body字段存在，直接使用新格式
    if (body != null) {
      return UiMessage({
        'msgId': serverMessage['msgId'] ?? '',
        'type': serverMessage['type'] ?? 'message',
        'reply': serverMessage['reply'] ?? {},
        'mentions': serverMessage['mentions'] ?? [],
        'body': body,
        'senderId': serverMessage['senderId'] ?? '',
        'senderName': serverMessage['senderName'] ?? '',
        'senderAvatar': serverMessage['senderAvatar'] ?? '',
        'isMe': serverMessage['isMe'] ?? false,
        'time': serverTime.isNotEmpty ? serverTime : serverCreated,
        'chatType': serverMessage['chatType'] ?? 'PRIVATE',
        'edited': serverMessage['edited'] ?? false,
        'files': serverMessage['files'] ?? [],
        'mimes': serverMessage['mimes'] ?? [],
        'names': serverMessage['names'] ?? [],
      });
    }

    // 兼容旧格式：如果只有content字段，就转换为新格式
    // 尝试解析JSON content获取files/mimes/names
    Map<String, dynamic> contentData = {};
    final contentStr = serverMessage['content'];
    if (contentStr is String && contentStr.isNotEmpty) {
      try {
        contentData = jsonDecode(contentStr);
      } catch (_) {}
    }

    return UiMessage({
      'msgId': serverMessage['msgId'] ?? serverMessage['id'] ?? '',
      'type': 'message',
      'reply': serverMessage['reply'] ?? contentData['reply'] ?? {},
      'mentions': serverMessage['mentions'] ?? contentData['mentions'] ?? [],
      'body': contentData['body'] ?? serverMessage['content'] ?? '',
      'senderId': serverMessage['senderId'] ?? '',
      'senderName': serverMessage['senderName'] ?? '',
      'senderAvatar': serverMessage['senderAvatar'] ?? '',
      'isMe': serverMessage['isMe'] ?? false,
      'time': serverTime.isNotEmpty ? serverTime : serverCreated,
      'chatType': serverMessage['chatType'] ?? 'PRIVATE',
      'edited': serverMessage['edited'] ?? false,
      'files': contentData['files'] ?? [],
      'mimes': contentData['mimes'] ?? [],
      'names': contentData['names'] ?? [],
    });
  }

  /// 创建新消息（用于发送）
  factory UiMessage.create({
    required String body,
    required bool isMe,
    required String senderId,
    String? senderName,
    String? senderAvatar,
    String? time,
    String chatType = 'PRIVATE',
    Map<String, dynamic>? reply,
    List<Map<String, dynamic>>? mentions,
    bool sending = false,
    bool failed = false,
    List<String>? files,
    List<String>? mimes,
    List<String>? names,
  }) {
    return UiMessage({
      'type': 'message',
      'reply': reply ?? {},
      'mentions': mentions ?? [],
      'body': body,
      'senderId': senderId,
      'senderName': senderName,
      'senderAvatar': senderAvatar,
      'isMe': isMe,
      'time': time ?? DateTime.now().toIso8601String(),
      'chatType': chatType,
      'sending': sending,
      'failed': failed,
      'files': files ?? [],
      'mimes': mimes ?? [],
      'names': names ?? [],
    });
  }

  /// 消息类型
  String get type => raw['type'] ?? 'message';

  /// 消息正文（纯文本）
  String get body => raw['body'] ?? '';

  /// 兼容旧代码：content字段映射到body
  String get content => body;

  /// 是否是自己发送的消息
  bool get isMe => raw['isMe'] ?? false;

  /// 发送者ID
  String get senderId => raw['senderId'] ?? '';

  /// 发送者名称
  String get senderName => raw['senderName'] ?? '';

  /// 发送者头像URL
  String get senderAvatar => raw['senderAvatar'] ?? '';

  /// 消息时间
  String get time => raw['time'] ?? '';

  /// 聊天类型
  String get chatType => raw['chatType'] ?? 'PRIVATE';

  /// 回复信息
  Map<String, dynamic> get reply {
    final replyData = raw['reply'];
    if (replyData == null) return {};
    // 处理类型转换：_Map<dynamic, dynamic> -> Map<String, dynamic>
    if (replyData is Map<String, dynamic>) {
      return replyData;
    }
    if (replyData is Map) {
      // 将Map<dynamic, dynamic>转换为Map<String, dynamic>
      final Map<String, dynamic> result = {};
      replyData.forEach((key, value) {
        result[key.toString()] = value;
      });
      return result;
    }
    return {};
  }

  /// 是否有回复
  bool get hasReply => reply.isNotEmpty && reply['messageId'] != null;

  /// 被回复的消息ID
  String? get replyMessageId => reply['messageId']?.toString();

  /// 被回复消息的预览文本
  String get replyPreview {
    final preview = reply['preview'];
    if (preview == null) return '';
    String raw;
    if (preview is String) {
      raw = preview;
    } else {
      raw = preview.toString();
    }
    try {
      final data = jsonDecode(raw);
      if (data is Map) {
        if (data['body'] is String && (data['body'] as String).isNotEmpty) {
          return data['body'];
        }
        if (data['names'] is List && (data['names'] as List).isNotEmpty) {
          return (data['names'] as List).first.toString();
        }
        if (data['files'] is List && (data['files'] as List).isNotEmpty) {
          return '[文件]';
        }
      }
    } catch (_) {}
    return raw;
  }

  /// 提及列表
  List<Map<String, dynamic>> get mentions {
    final mentionsData = raw['mentions'];
    if (mentionsData == null) return [];
    if (mentionsData is List<Map<String, dynamic>>) {
      return mentionsData;
    }
    if (mentionsData is List) {
      // 处理List<dynamic>转换为List<Map<String, dynamic>>
      return mentionsData.map((item) {
        if (item is Map<String, dynamic>) {
          return item;
        }
        if (item is Map) {
          final Map<String, dynamic> result = {};
          item.forEach((key, value) {
            result[key.toString()] = value;
          });
          return result;
        }
        return <String, dynamic>{};
      }).toList().cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// 是否有提及
  bool get hasMentions => mentions.isNotEmpty;

  /// 被@的用户ID列表
  List<String> get mentionedUserIds {
    return mentions.map((m) => m['userId']?.toString() ?? '').where((id) => id.isNotEmpty).toList();
  }

  /// 被@的用户名称列表
  List<String> get mentionedUserNames {
    return mentions.map((m) => m['name']?.toString() ?? '').where((name) => name.isNotEmpty).toList();
  }

  /// 转换为Map（用于存储或传输）
  Map<String, dynamic> toMap() {
    return Map<String, dynamic>.from(raw);
  }

  /// 转换为服务器格式（用于发送）
  Map<String, dynamic> toServerFormat() {
    return {
      'type': type,
      'reply': reply,
      'mentions': mentions,
      'body': body,
    };
  }

  /// 转换为JSON字符串
  String toJson() {
    return jsonEncode(raw);
  }

  /// 复制并修改某些字段
  UiMessage copyWith({
    String? type,
    String? body,
    bool? isMe,
    String? senderId,
    String? senderName,
    String? senderAvatar,
    String? time,
    Map<String, dynamic>? reply,
    List<Map<String, dynamic>>? mentions,
    bool? sending,
    bool? failed,
    bool? edited,
    bool? read,
    String? readAt,
    List<String>? files,
    List<String>? mimes,
    List<String>? names,
  }) {
    final newMap = Map<String, dynamic>.from(raw);
    if (type != null) newMap['type'] = type;
    if (body != null) newMap['body'] = body;
    if (isMe != null) newMap['isMe'] = isMe;
    if (senderId != null) newMap['senderId'] = senderId;
    if (senderName != null) newMap['senderName'] = senderName;
    if (senderAvatar != null) newMap['senderAvatar'] = senderAvatar;
    if (time != null) newMap['time'] = time;
    if (reply != null) newMap['reply'] = reply;
    if (mentions != null) newMap['mentions'] = mentions;
    if (sending != null) newMap['sending'] = sending;
    if (failed != null) newMap['failed'] = failed;
    if (edited != null) newMap['edited'] = edited;
    if (read != null) newMap['read'] = read;
    if (readAt != null) newMap['readAt'] = readAt;
    if (files != null) newMap['files'] = files;
    if (mimes != null) newMap['mimes'] = mimes;
    if (names != null) newMap['names'] = names;
    return UiMessage(newMap);
  }

  @override
  String toString() {
    return 'UiMessage(type: $type, body: $body, isMe: $isMe, senderName: $senderName, hasReply: $hasReply, hasMentions: $hasMentions)';
  }
}