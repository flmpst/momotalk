import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'dart:async';
import 'dart:convert';

/// 消息数据库服务
/// 负责消息的本地存储和检索，使用 SQLite 实现
/// 
/// 数据模型：
/// - id: 自增主键
/// - senderId: 发送者 ID
/// - receiverId: 接收者 ID（私聊为对方 ID，群聊为群组 ID）
/// - chatType: 聊天类型（PRIVATE/GROUP）
/// - content: 消息内容（JSON 格式，支持结构化消息）
/// - senderName: 发送者名称
/// - createdAt: 创建时间
/// - chatKey: 聊天键（用于快速查询特定聊天的消息）
/// 
/// 特性：
/// - 单例模式，全局共享数据库实例
/// - 支持数据库版本升级
/// - 自动去重（基于 senderId + receiverId + createdAt）
class MessageDatabaseService {
  static final MessageDatabaseService _instance = MessageDatabaseService._internal();
  factory MessageDatabaseService() => _instance;
  MessageDatabaseService._internal();

  Database? _database;

  // 获取数据库实例
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  // 初始化数据库
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'momotalk_messages.db');

    return await openDatabase(
      path,
      version: 2, // 升级版本号以支持新格式
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  // 创建数据库表
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        senderId TEXT NOT NULL,
        receiverId TEXT NOT NULL,
        chatType TEXT NOT NULL,
        content TEXT NOT NULL,
        senderName TEXT,
        createdAt TEXT NOT NULL,
        chatKey TEXT NOT NULL
      )
    ''');

    // 创建索引以提高查询性能
    await db.execute('CREATE INDEX idx_chatKey ON messages(chatKey)');
    await db.execute('CREATE INDEX idx_createdAt ON messages(createdAt)');
  }

  // 升级数据库
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // 添加新字段或修改表结构
      // content字段已经是TEXT类型，可以存储JSON
    }
  }

  // 生成聊天键
  String _getChatKey(String userId1, String userId2, String chatType) {
    if (chatType == 'GROUP') {
      return 'GROUP_$userId2';
    } else {
      final ids = [userId1, userId2]..sort();
      return 'PRIVATE_${ids[0]}_${ids[1]}';
    }
  }

  // 保存消息到数据库
  Future<void> saveMessage(Map<String, dynamic> message) async {
    final db = await database;
    final chatKey = _getChatKey(
      message['senderId'] ?? '',
      message['receiverId'] ?? '',
      message['chatType'] ?? 'PRIVATE',
    );

    // 检查消息是否已存在
    final existing = await db.query(
      'messages',
      where: 'senderId = ? AND receiverId = ? AND createdAt = ?',
      whereArgs: [
        message['senderId'],
        message['receiverId'],
        message['createdAt'],
      ],
    );

    if (existing.isEmpty) {
      // 构建JSON格式的内容
      final contentJson = _buildContentJson(message);

      await db.insert(
        'messages',
        {
          'senderId': message['senderId'] ?? '',
          'receiverId': message['receiverId'] ?? '',
          'chatType': message['chatType'] ?? 'PRIVATE',
          'content': contentJson,
          'senderName': message['senderName'] ?? '',
          'createdAt': message['createdAt'] ?? DateTime.now().toIso8601String(),
          'chatKey': chatKey,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  // 构建JSON格式的内容
  String _buildContentJson(Map<String, dynamic> message) {
    // 如果消息已经是新格式（有body字段），直接序列化
    if (message.containsKey('body')) {
      return jsonEncode({
        'type': message['type'] ?? 'message',
        'reply': message['reply'] ?? {},
        'mentions': message['mentions'] ?? [],
        'body': message['body'] ?? '',
      });
    }

    // 兼容旧格式，转换为新格式
    return jsonEncode({
      'type': 'message',
      'reply': message['reply'] ?? {},
      'mentions': message['mentions'] ?? [],
      'body': message['content'] ?? '',
    });
  }

  // 加载聊天历史记录
  Future<List<Map<String, dynamic>>> loadHistory(
    String myUserId,
    String targetId,
    String chatType,
  ) async {
    final db = await database;
    final chatKey = _getChatKey(myUserId, targetId, chatType);

    final results = await db.query(
      'messages',
      where: 'chatKey = ?',
      whereArgs: [chatKey],
      orderBy: 'createdAt ASC',
    );

    return results.map((msg) {
      final contentStr = msg['content'] as String;
      Map<String, dynamic> contentData = {};

      try {
        contentData = jsonDecode(contentStr);
      } catch (e) {
        // 兼容旧格式：如果不是JSON，直接使用content字段
        contentData = {'body': contentStr};
      }

      return {
        'type': contentData['type'] ?? 'message',
        'reply': contentData['reply'] ?? {},
        'mentions': contentData['mentions'] ?? [],
        'body': contentData['body'] ?? contentStr,
        'senderId': msg['senderId'] as String,
        'senderName': msg['senderName'] as String? ?? 'Unknown',
        'time': msg['createdAt'] as String,
        'isMe': msg['senderId'] == myUserId,
        'chatType': msg['chatType'] as String? ?? 'PRIVATE',
      };
    }).toList();
  }

  // 批量保存消息
  Future<void> saveMessages(List<Map<String, dynamic>> messages) async {
    final db = await database;
    final batch = db.batch();

    for (final message in messages) {
      final chatKey = _getChatKey(
        message['senderId'] ?? '',
        message['receiverId'] ?? '',
        message['chatType'] ?? 'PRIVATE',
      );

      final contentJson = _buildContentJson(message);

      batch.insert(
        'messages',
        {
          'senderId': message['senderId'] ?? '',
          'receiverId': message['receiverId'] ?? '',
          'chatType': message['chatType'] ?? 'PRIVATE',
          'content': contentJson,
          'senderName': message['senderName'] ?? '',
          'createdAt': message['createdAt'] ?? DateTime.now().toIso8601String(),
          'chatKey': chatKey,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    await batch.commit(noResult: true);
  }

  // 清除指定聊天的消息
  Future<void> clearChatHistory(
    String myUserId,
    String targetId,
    String chatType,
  ) async {
    final db = await database;
    final chatKey = _getChatKey(myUserId, targetId, chatType);

    await db.delete(
      'messages',
      where: 'chatKey = ?',
      whereArgs: [chatKey],
    );
  }

  // 清除所有消息
  Future<void> clearAllMessages() async {
    final db = await database;
    await db.delete('messages');
  }

  // 获取所有聊天会话
  Future<List<Map<String, dynamic>>> getAllChats(String myUserId) async {
    final db = await database;

    // 查询所有不同的聊天键
    final results = await db.rawQuery('''
      SELECT DISTINCT chatKey, 
             MAX(createdAt) as lastMessageTime,
             COUNT(*) as messageCount
      FROM messages
      GROUP BY chatKey
      ORDER BY lastMessageTime DESC
    ''');

    return results.map((chat) => {
      'chatKey': chat['chatKey'] as String,
      'lastMessageTime': chat['lastMessageTime'] as String,
      'messageCount': chat['messageCount'] as int,
    }).toList();
  }

  // 根据消息ID查找消息（用于reply功能）
  Future<Map<String, dynamic>?> findMessageById(String messageId) async {
    final db = await database;
    
    // 这里需要根据实际情况调整查询逻辑
    // 如果messageId是数据库的id字段
    final results = await db.query(
      'messages',
      where: 'id = ?',
      whereArgs: [messageId],
      limit: 1,
    );

    if (results.isEmpty) return null;

    final msg = results.first;
    final contentStr = msg['content'] as String;
    Map<String, dynamic> contentData = {};

    try {
      contentData = jsonDecode(contentStr);
    } catch (e) {
      contentData = {'body': contentStr};
    }

    return {
      'id': msg['id'] as int,
      'type': contentData['type'] ?? 'message',
      'reply': contentData['reply'] ?? {},
      'mentions': contentData['mentions'] ?? [],
      'body': contentData['body'] ?? contentStr,
      'senderId': msg['senderId'] as String,
      'senderName': msg['senderName'] as String? ?? 'Unknown',
      'time': msg['createdAt'] as String,
    };
  }

  // 关闭数据库连接
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}