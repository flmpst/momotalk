import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AppFunctions {
  // 属性
  String serverUrl = '';
  String myToken = '';
  String myUserId = '';
  String currentChatId = '';
  String currentChatName = '';
  String currentChatType = 'PRIVATE';

  // 本地消息存储
  Map<String, List<dynamic>> localMessages = {};

  // 解包后端响应，返回 data 字段（后端返回 {success, data} 格式）
  dynamic _unwrapResponse(http.Response response) {
    final resp = jsonDecode(response.body);
    if (resp is Map<String, dynamic> && resp.containsKey('success')) {
      return resp['data'];
    }
    return resp;
  }

  // 初始化本地存储
  Future<void> initDatabase() async {
    localMessages = {};
    print('✅ [本地存储] 初始化完成 (使用内存存储)');
  }

  // 保存消息到本地
  void saveMessageToLocal(Map<String, dynamic> msg) {
    final chatKey = getChatKey(msg['senderId'], msg['receiverId'], msg['chatType'] ?? 'PRIVATE');

    if (!localMessages.containsKey(chatKey)) {
      localMessages[chatKey] = [];
    }

    // 检查是否已存在 (避免重复)
    final exists = localMessages[chatKey]!.any((m) =>
      m['senderId'] == msg['senderId'] &&
      m['receiverId'] == msg['receiverId'] &&
      m['createdAt'] == msg['createdAt']
    );

    if (!exists) {
      localMessages[chatKey]!.add(msg);
      // 按时间排序
      localMessages[chatKey]!.sort((a, b) =>
        DateTime.parse(a['createdAt']).compareTo(DateTime.parse(b['createdAt']))
      );
    }
  }

  // 从本地加载聊天记录
  List<dynamic> loadHistoryFromLocal(String targetId, String chatType) {
    final chatKey = getChatKey(myUserId, targetId, chatType);
    return localMessages[chatKey] ?? [];
  }

  // 生成聊天键
  String getChatKey(String userId1, String userId2, String chatType) {
    if (chatType == 'GROUP') {
      return 'GROUP_$userId2';
    } else {
      final ids = [userId1, userId2]..sort();
      return 'PRIVATE_${ids[0]}_${ids[1]}';
    }
  }

  // 开启聊天
  Future<void> openChat(String uid, String name, String chatType) async {
    print('📱 [打开聊天] uid: $uid, name: $name, chatType: $chatType');
    currentChatId = uid;
    currentChatName = name;
    currentChatType = chatType ?? 'PRIVATE';
    print('📱 [打开聊天] 设置后 currentChatId: $currentChatId');
    await loadHistory(uid, chatType ?? 'PRIVATE');
  }

  // 发送消息
  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    print('📤 [发送消息] 我的ID: $myUserId');
    print('📤 [发送消息] 目标ID: $currentChatId');
    print('📤 [发送消息] 类型: $currentChatType');
    print('📤 [发送消息] 内容: $text');

    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/messages'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({
          'conversationId': currentChatId,
          'content': text,
          'messageType': 'TEXT',
        }),
      );

      if (response.statusCode == 200) {
        print('📤 [发送消息] 发送成功: ${response.body}');
      } else {
        print('📤 [发送消息] 发送失败: ${response.body}');
      }
    } catch (e) {
      print('📤 [发送消息] 请求异常: $e');
    }
  }

  // 登录
  Future<Map<String, dynamic>> login(String name, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'name': name, 'password': password}),
      );

      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        // 后端返回 {success: true, data: {id, name, token, friendCode}}
        if (resp['success'] == true && resp['data'] != null) {
          return resp['data'];
        }
        return resp;
      } else {
        return {'error': '登录失败: ${response.statusCode}'};
      }
    } catch (e) {
      return {'error': '登录异常: $e'};
    }
  }

  // 注册
  Future<Map<String, dynamic>> register(String name, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'name': name, 'password': password}),
      );

      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        // 后端返回 {success: true, data: {id, name, friendCode}}
        if (resp['success'] == true && resp['data'] != null) {
          return resp['data'];
        }
        return resp;
      } else {
        return {'error': '注册失败: ${response.statusCode}'};
      }
    } catch (e) {
      return {'error': '注册异常: $e'};
    }
  }

  // 加载会话列表
  Future<void> loadConversations() async {
    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/conversations'),
        headers: {'Authorization': 'Bearer $myToken'},
      );

      if (response.statusCode == 200) {
        final data = _unwrapResponse(response);
        print('📋 [会话列表] 响应: $data');
        // 这里需要更新联系人模型
      }
    } catch (e) {
      print('📋 [会话列表] 请求异常: $e');
    }
  }

  // 搜索并添加好友
  Future<Map<String, dynamic>> searchAndAddUser(String friendCode) async {
    print('🔍 [添加好友] 开始添加, friendCode: $friendCode');

    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/friends/add'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'friendCode': friendCode}),
      );

      if (response.statusCode == 200) {
        final result = _unwrapResponse(response);
        await loadConversations(); // 刷新列表
        return result;
      } else {
        return {'error': '添加失败, 状态码: ${response.statusCode}'};
      }
    } catch (e) {
      return {'error': '添加异常: $e'};
    }
  }

  // 获取好友列表
  Future<void> loadFriends() async {
    print('👥 [好友列表] 开始加载...');

    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/friends/list'),
        headers: {'Authorization': 'Bearer $myToken'},
      );

      if (response.statusCode == 200) {
        final data = _unwrapResponse(response);
        print('👥 [好友列表] 加载完成, 数据: $data');
        // 这里需要更新联系人模型
      }
    } catch (e) {
      print('👥 [好友列表] 请求异常: $e');
    }
  }

  // 发送私聊消息
  Future<Map<String, dynamic>> sendPrivateMessage(
    String targetId,
    String content,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/messages'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({
          'conversationId': targetId,
          'content': content,
          'messageType': 'TEXT',
        }),
      );

      if (response.statusCode == 200) {
        await loadConversations(); // 刷新列表
        return _unwrapResponse(response);
      } else {
        return {'error': '发送失败'};
      }
    } catch (e) {
      return {'error': '发送异常: $e'};
    }
  }

  // 加载聊天历史
  Future<void> loadHistory(String targetId, String chatType) async {
    print('📂 [加载历史] 开始加载, targetId: $targetId, chatType: $chatType');

    // 1. 先从本地加载
    final localMsgs = loadHistoryFromLocal(targetId, chatType ?? 'PRIVATE');
    print('📂 [本地历史] 加载完成, 条数: ${localMsgs.length}');

    // 2. 从服务器拉取历史记录
    try {
      final url = '$serverUrl/api/messages/$targetId?limit=50';
      print('🌐 [服务器历史] 请求URL: $url');

      final response = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $myToken'},
      );

      if (response.statusCode == 200) {
        final data = _unwrapResponse(response);
        print('🌐 [服务器历史] 同步完成, 条数: ${data.length}');

        // 保存到本地
        for (final msg in data) {
          saveMessageToLocal({
            'senderId': msg['senderId'],
            'receiverId': msg['receiverId'] ?? targetId,
            'chatType': chatType ?? 'PRIVATE',
            'content': msg['content'],
            'createdAt': msg['createdAt'],
          });
        }

        // 重新加载本地数据
        final updatedMsgs = loadHistoryFromLocal(targetId, chatType ?? 'PRIVATE');
        print('📥 [最终历史] 加载完成, 总条数: ${updatedMsgs.length}');
      } else {
        print('🌐 [服务器历史] 请求失败, 状态码: ${response.statusCode}');
      }
    } catch (e) {
      print('🌐 [服务器历史] 请求异常: $e');
    }
  }

  // 标记会话已读
  Future<void> markAsRead(String chatType, String targetId) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/conversations/read'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'type': chatType, 'targetId': targetId}),
      );

      if (response.statusCode == 200) {
        print('✅ 已标记已读');
        await loadConversations(); // 刷新列表
      }
    } catch (e) {
      print('❌ 标记已读异常: $e');
    }
  }

  // 创建群组
  Future<Map<String, dynamic>> createGroup(
    String name,
    List<String> memberIds,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/groups/create'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'name': name, 'memberIds': memberIds}),
      );

      if (response.statusCode == 200) {
        final group = _unwrapResponse(response);
        await loadConversations(); // 刷新列表
        return group;
      } else {
        return {'error': '创建群组失败'};
      }
    } catch (e) {
      return {'error': '创建群组异常: $e'};
    }
  }

  // 加入群组
  Future<Map<String, dynamic>> joinGroup(String groupCode) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/groups/join'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'groupCode': groupCode}),
      );

      if (response.statusCode == 200) {
        await loadConversations(); // 刷新列表
        return {'success': true};
      } else {
        return {'error': '加入群组失败'};
      }
    } catch (e) {
      return {'error': '加入群组异常: $e'};
    }
  }

  // 搜索并加入群组 (通过群邀请码)
  Future<Map<String, dynamic>> searchAndJoinGroup(String groupCode) async {
    print('🔍 [加入群组] 开始搜索, groupCode: $groupCode');

    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/groups/join'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'groupCode': groupCode}),
      );

      if (response.statusCode == 200) {
        final result = _unwrapResponse(response);
        await loadConversations(); // 刷新列表
        return result;
      } else {
        return {'error': '加入群组失败, 状态码: ${response.statusCode}'};
      }
    } catch (e) {
      return {'error': '加入群组异常: $e'};
    }
  }

  // 退出群组
  Future<Map<String, dynamic>> leaveGroup(String groupId) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/groups/leave'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'groupId': groupId}),
      );

      if (response.statusCode == 200) {
        await loadConversations(); // 刷新列表
        return _unwrapResponse(response);
      } else {
        return {'error': '退出群组失败'};
      }
    } catch (e) {
      return {'error': '退出群组异常: $e'};
    }
  }

  // 解散群组
  Future<Map<String, dynamic>> destroyGroup(String groupId) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/groups/destroy'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'groupId': groupId}),
      );

      if (response.statusCode == 200) {
        await loadConversations(); // 刷新列表
        return _unwrapResponse(response);
      } else {
        return {'error': '解散群组失败'};
      }
    } catch (e) {
      return {'error': '解散群组异常: $e'};
    }
  }

  // 踢人
  Future<Map<String, dynamic>> kickFromGroup(
    String groupId,
    String targetUserId,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$serverUrl/api/groups/kick'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'groupId': groupId, 'targetUserId': targetUserId}),
      );

      if (response.statusCode == 200) {
        await loadConversations(); // 刷新列表
        return {'success': true};
      } else {
        return {'error': '踢人失败'};
      }
    } catch (e) {
      return {'error': '踢人异常: $e'};
    }
  }

  // 获取群成员列表
  Future<Map<String, dynamic>> getGroupMembers(String groupId) async {
    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/groups/$groupId/members'),
        headers: {'Authorization': 'Bearer $myToken'},
      );

      if (response.statusCode == 200) {
        final members = _unwrapResponse(response);
        // 转换数据格式：将 role 转换为 isAdmin
        final convertedMembers = members.map<Map<String, dynamic>>((member) => {
          'userId': member['userId'],
          'userName': member['userName'],
          'avatar': member['avatar'] ?? '',
          'bio': member['bio'] ?? '',
          'isAdmin': member['role'] == 'ADMIN' || member['role'] == 'OWNER',
        }).toList();

        return {'members': convertedMembers, 'success': true};
      } else {
        return {'error': '获取群成员失败'};
      }
    } catch (e) {
      return {'error': '获取群成员异常: $e'};
    }
  }

  // 获取群组详细信息
  Future<Map<String, dynamic>> getGroupInfo(String groupId) async {
    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/groups/$groupId'),
        headers: {'Authorization': 'Bearer $myToken'},
      );

      if (response.statusCode == 200) {
        return _unwrapResponse(response);
      } else {
        return {'error': '获取群组信息失败'};
      }
    } catch (e) {
      return {'error': '获取群组信息异常: $e'};
    }
  }

  // 更新群公告
  Future<Map<String, dynamic>> updateGroupAnnouncement(
    String groupId,
    String announcement,
  ) async {
    try {
      final response = await http.patch(
        Uri.parse('$serverUrl/api/groups/$groupId/announcement'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'announcement': announcement}),
      );

      if (response.statusCode == 200) {
        return _unwrapResponse(response);
      } else {
        return {'error': '更新群公告失败'};
      }
    } catch (e) {
      return {'error': '更新群公告异常: $e'};
    }
  }

  // 更新用户资料
  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    try {
      final response = await http.patch(
        Uri.parse('$serverUrl/api/auth/profile'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode(data),
      );

      if (response.statusCode == 200) {
        final res = _unwrapResponse(response);
        print('📝 [更新资料] 成功拿到响应: $res');
        return {'success': true, 'result': res};
      } else {
        print('❌ 更新请求失败，状态码: ${response.statusCode}');
        return {'success': false, 'result': null};
      }
    } catch (e) {
      print('❌ 解析响应失败: $e');
      return {'success': false, 'result': null};
    }
  }

  // 处理注册
  Future<void> handleRegister(String username, String password) async {
    print('📡 准备发送注册申请到: $serverUrl');

    final userData = await register(username, password);
    if (userData.containsKey('error')) {
      print('❌ 注册失败: ${userData['error']}');
    } else {
      print('✅ 注册成功，收到数据 ID: ${userData['id']}');
      if (userData['id'] != null) {
        // 这里需要调用登录完成处理
      } else {
        print('❌ 严重错误：后端返回的用户数据中缺少 ID 字段');
      }
    }
  }
}