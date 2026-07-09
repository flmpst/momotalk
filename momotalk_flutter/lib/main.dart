import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as http;
import 'package:system_tray/system_tray.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'models/chat_state.dart';
import 'models/ui_message.dart';
import 'pages/server_select_page.dart';
import 'pages/login_page.dart';
import 'pages/register_page.dart';
import 'pages/chat_page.dart';
import 'pages/timeline_page.dart';
import 'pages/profile_edit_page.dart';
import 'widgets/side_bar.dart';
import 'widgets/contact_list.dart';
import 'widgets/create_group_dialog.dart';
import 'widgets/group_manage_dialog.dart';
import 'widgets/admin_panel_dialog.dart';
import 'widgets/device_manage_dialog.dart';
import 'theme/app_colors.dart';
import 'services/timeline_service.dart';
import 'services/notification_service.dart';
import 'l10n/app_localizations.dart';
import 'utils/context_menu.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  disableBrowserContextMenu();
  runApp(const MoMoTalkApp());
}

class MoMoTalkApp extends StatelessWidget {
  const MoMoTalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ChatState(),
      child: Consumer<ChatState>(
        builder: (context, chatState, _) => MaterialApp(
          title: 'MoMoTalk',
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: chatState.resolvedThemeMode,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('en', ''),
            Locale('zh', ''),
          ],
          home: const MainWindow(),
        ),
      ),
    );
  }
}

/// MoMoTalk Flutter 客户端主入口
/// 蔚蓝档案 Momotalk 风格的即时通讯应用
/// 
/// 架构：
/// - ChangeNotifierProvider 管理全局状态
/// - WebSocket 实现实时消息推送
/// - SQLite 本地缓存消息
/// - 支持深色/浅色模式（跟随系统）
/// 
/// 页面流程：
/// ServerSelect -> Login/Register -> Chat (主界面)
/// 
/// 主要功能：
/// - 好友系统（添加/请求/确认）
/// - 私聊/群组聊天
/// - Timeline 社交（发帖/点赞/评论）
/// - 文件/图片/视频上传
/// - 消息撤回/编辑
/// - 在线状态/Typing 指示器

/// 主窗口组件
/// 管理应用的核心状态和页面切换
/// 包含：用户信息、WebSocket连接、会话列表、消息列表
class MainWindow extends StatefulWidget {
  const MainWindow({super.key});

  @override
  State<MainWindow> createState() => _MainWindowState();
}

/// 主窗口状态类
/// 管理全局状态变量和业务逻辑
class _MainWindowState extends State<MainWindow> with WidgetsBindingObserver {
String get _deviceType {
  if (kIsWeb) return 'pc';
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) return 'pc';
  if (Platform.isAndroid) return MediaQuery.of(context).size.shortestSide >= 600 ? 'pad' : 'phone';
  if (Platform.isIOS) return MediaQuery.of(context).size.shortestSide >= 600 ? 'pad' : 'phone';
  return 'unknown';
}

  // 全局状态变量
  String serverUrl = "http://127.0.0.1:3000";
  String socketUrl = "ws://127.0.0.1:3000/ws";
  String myUserId = "";
  String myUserName = "";
  String myFriendCode = "";
  String myToken = "";
  String myAvatar = "";
  String myBio = "";
  String myRole = "user";
  String currentChatId = "";
  String currentChatName = "";
  String currentChatType = "PRIVATE";

  // 数据模型
  final List<Map<String, dynamic>> contacts = [];
  final List<UiMessage> messages = [];
  // ACK 跟踪：clientMsgId -> msgIndex
  final Map<String, int> _pendingAcks = {};
  static const int _ackTimeoutSeconds = 5;
  final ValueNotifier<int> _messageRefreshNotifier = ValueNotifier<int>(0);

  // Timeline 页面引用
  final GlobalKey<TimelinePageState> _timelineKey = GlobalKey<TimelinePageState>();
  Widget? _cachedTimelinePage;
  final ValueNotifier<int> _timelineRefreshNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> _commentRefreshNotifier = ValueNotifier<int>(0);
  final ValueNotifier<String> _lastCommentPostId = ValueNotifier<String>('');

  // WebSocket 连接
  WebSocketChannel? socket;
  StreamSubscription? _socketSubscription;
  final List<Timer> _pendingTimers = [];
  int _wsReconnectAttempt = 0;
  bool _wsClosing = false;
  int _clientMsgSeq = 0;

  // 响应式判断
  bool get isMobile => MediaQuery.of(context).size.width < 600;
  // 通知服务

  final NotificationService _notificationService = NotificationService();

  // 系统托盘

  final SystemTray _systemTray = SystemTray();
  final AppWindow _appWindow = AppWindow();
  Menu? _trayMenu;
  static const _trayChannel = MethodChannel('momotalk/tray');

  // 应用生命周期

  bool _isAppActive = true;
  // 当前页面：0=聊天，1=我的
  int currentPage = 0;

  // 是否显示服务器选择页面
  bool _showServerSelect = true;
  // 是否显示注册页面
  bool _showRegister = false;

  // 好友请求列表
  List<Map<String, dynamic>> _friendRequests = [];

  // 分页状态
  bool _hasMoreHistory = true;
  bool _isLoadingHistory = false;

  // 正在输入的用户名
  String _typingUserName = '';

  // ChatPage的GlobalKey，用于控制滚动
  final GlobalKey<ChatPageState> _chatPageKey = GlobalKey<ChatPageState>();

  // ========== API 辅助方法 ==========

  /// 发送 HTTP 请求的统一方法
  /// [method] HTTP 方法（GET, POST, PATCH, DELETE）
  /// [path] API 路径（如 /api/conversations）
  /// [body] 请求体（可选，POST/PATCH 时使用）
  /// 返回 Response 对象，失败时返回 null
  Future<http.Response?> _apiRequest(String method, String path, {Map<String, dynamic>? body}) async {
    try {
      final uri = Uri.parse('$serverUrl$path');
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $myToken',
      };
      final client = http.Client();
      try {
        http.Response response;
        switch (method.toUpperCase()) {
          case 'POST':
            response = await client.post(uri, headers: headers, body: body != null ? jsonEncode(body) : null).timeout(const Duration(seconds: 15));
            break;
          case 'PATCH':
            response = await client.patch(uri, headers: headers, body: body != null ? jsonEncode(body) : null).timeout(const Duration(seconds: 15));
            break;
          case 'DELETE':
            response = await client.delete(uri, headers: headers).timeout(const Duration(seconds: 15));
            break;
          default: // GET
            response = await client.get(uri, headers: headers).timeout(const Duration(seconds: 15));
        }
        return response;
      } finally {
        client.close();
      }
    } catch (e) {
      debugPrint('API 请求失败: $method $path - $e');
      return null;
    }
  }

  /// 解包后端响应，返回 data 字段（后端返回 {success, data} 格式）
  dynamic _unwrapResponse(http.Response response) {
    final resp = jsonDecode(response.body);
    if (resp is Map<String, dynamic> && resp.containsKey('success')) {
      return resp['data'];
    }
    return resp;
  }

  /// 初始化：检查自动登录
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationService.init().then((_) async {
      final granted = await _notificationService.requestAndroidPermission();
      if (granted == false) {
        print('⚠️ 用户拒绝了通知权限，Android 13+ 需要手动开启');
      }
    });
    _notificationService.onNotificationTap = _onNotificationTap;
    if (!kIsWeb) _initSystemTray();
    _checkAutoLogin();
  }

  Future<void> _initSystemTray() async {
    if (kIsWeb || Platform.isAndroid) return;
    try {
      await _systemTray.initSystemTray(
        iconPath: 'assets/icon.ico',
        toolTip: 'MoMoTalk',
      );
      _trayMenu = Menu();
      await _trayMenu!.buildFrom([
        MenuItemLabel(
          label: '显示窗口',
          onClicked: (item) => _appWindow.show(),
        ),
        MenuItemLabel(
          label: '退出',
          onClicked: (item) async {
            await _systemTray.destroy();
            await _trayChannel.invokeMethod('quit');
          },
        ),
      ]);
      await _systemTray.setContextMenu(_trayMenu!);
      _systemTray.registerSystemTrayEventHandler((event) {
        if (event == kSystemTrayEventClick) {
          _appWindow.show();
        } else if (event == kSystemTrayEventRightClick) {
          _systemTray.popUpContextMenu();
        }
      });
    } catch (e) {
      print('⚠️ 系统托盘初始化失败: $e');
    }
  }

  /// 检查本地存储的 token，尝试自动登录
  Future<void> _checkAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final savedUrl = prefs.getString('serverUrl');

    if (savedUrl != null && savedUrl.isNotEmpty) {
      serverUrl = savedUrl;
      socketUrl = '${savedUrl.replaceFirst('http://', 'ws://').replaceFirst('https://', 'wss://')}/ws';
    }

    if (token != null && token.isNotEmpty) {
      _validateToken(token);
    } else {
      setState(() {
        _showServerSelect = true;
        _showRegister = false;
      });
    }
  }

  Future<void> _validateToken(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/auth/me'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        // 后端返回 {success: true, data: {id, name, ...}}
        final user = resp['success'] == true ? resp['data'] : resp;
        // 将token也传递给_handleLoginDone，因为/api/auth/me接口可能不返回token
        _handleLoginDone(user, serverUrl, token: token);
      } else {
        setState(() {
          myToken = "";
        });
      }
    } catch (e) {
      print('验证token失败: $e');
    }
  }

  void _handleLoginDone(Map<String, dynamic> user, String url, {String? token}) {
    final finalToken = token ?? user['token'] ?? '';
    final userId = user['id'] ?? '';

    final wsUrl = '${url.replaceFirst(RegExp(r'^http://', caseSensitive: false), 'ws://')
        .replaceFirst(RegExp(r'^https://', caseSensitive: false), 'wss://')}/ws';

    setState(() {
      myToken = finalToken;
      myUserId = userId;
      myUserName = user['name'] ?? '';
      myFriendCode = user['friendCode'] ?? '';
      myAvatar = user['avatar'] ?? '';
      myBio = user['bio'] ?? '';
      myRole = user['role'] ?? 'user';
      serverUrl = url;
      socketUrl = wsUrl;
      _showServerSelect = false;
    });

    if (!mounted) return;
    final chatState = Provider.of<ChatState>(context, listen: false);
    chatState.myUserId = userId;
    chatState.myUserName = user['name'] ?? '';
    chatState.myFriendCode = user['friendCode'] ?? '';
    chatState.myToken = finalToken;
    chatState.myBio = user['bio'] ?? '';
    chatState.serverUrl = url;
    chatState.socketUrl = wsUrl;

    _saveTokenToStorage(finalToken);
    _connectWebSocket();
    _loadConversations();
    _cachedTimelinePage = null; // invalidate so TimelinePage re-created with new token
  }
  
  Future<void> _saveTokenToStorage(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', token);
      await prefs.setString('serverUrl', serverUrl);
      print('✅ Token和服务器地址已保存到本地存储');
    } catch (e) {
      print('❌ 保存token失败: $e');
    }
  }

  /// 建立 WebSocket 连接
  /// 连接后发送认证消息，监听新消息和群组解散事件
  /// 断线自动重连（3秒延迟）
  void _connectWebSocket() {
    print('🏠 [MainWindow] _connectWebSocket 开始');
    print('🏠 [MainWindow] 连接地址: "$socketUrl"');

    // 关闭旧连接，防止 onDone 触发死循环重连
    _wsClosing = true;
    _socketSubscription?.cancel();
    _socketSubscription = null;
    socket?.sink.close();
    socket = null;
    _wsClosing = false;

    try {
      socket = WebSocketChannel.connect(Uri.parse(socketUrl));
      print('🏠 [MainWindow] WebSocket 连接成功');
      _wsReconnectAttempt = 0;
      
      _socketSubscription = socket?.stream.listen(
        (message) => _handleSocketMessage(message),
        onError: (error) {
          print('🏠 [MainWindow] WebSocket error: $error');
        },
        onDone: () {
          if (_wsClosing) return;
          socket = null;
          _wsReconnectAttempt++;
          final delay = (_wsReconnectAttempt <= 5 ? _wsReconnectAttempt : 5) * 2;
          print('🏠 [MainWindow] WebSocket closed, $delay秒后重连 (第$_wsReconnectAttempt次)...');
          if (myToken.isNotEmpty) {
            Timer? reconnectTimer;
            reconnectTimer = Timer(Duration(seconds: delay), () {
              _pendingTimers.remove(reconnectTimer);
              if (mounted && myToken.isNotEmpty) _connectWebSocket();
            });
            _pendingTimers.add(reconnectTimer);
          }
        },
        cancelOnError: false,
      );

      // 发送认证消息（含 device 字段用于多设备管理）
      final authMessage = jsonEncode({
        'event': 'auth',
        'data': {'token': myToken, 'device': _deviceType},
      });
      final safeAuth = jsonDecode(authMessage);
      if (safeAuth is Map<String, dynamic> && safeAuth['data'] is Map<String, dynamic>) {
        safeAuth['data']['token'] = '***';
      }
      print('🏠 [MainWindow] WebSocket 发送: ${jsonEncode(safeAuth)}');
      socket?.sink.add(authMessage);

      // 加载好友请求
      _loadFriendRequests();
      print('🏠 [MainWindow] 认证消息已发送');
    } catch (e) {
      print('WebSocket connection failed: $e');
    }
  }

  /// 处理 WebSocket 消息
  /// 支持事件类型：new_message, group_destroyed, new_comment
  void _handleSocketMessage(dynamic message) {
    try {
      final raw = jsonDecode(message);
      // 后端发送格式: {event: "new_message", data: {senderId, targetId, content, ...}}
      final eventType = raw['event'] ?? raw['type'];
      final data = raw['data'] ?? raw;
      if (eventType == 'new_message') {
        _handleNewMessage(data);
      } else if (eventType == 'group_destroyed') {
        _handleGroupDestroyed(data);
      } else if (eventType == 'group_name_updated') {
        final groupId = data['groupId'] as String?;
        final name = data['name'] as String?;
        if (groupId != null && name != null) {
          setState(() {
            if (currentChatId == groupId) currentChatName = name;
          });
          _loadConversations();
        }
      } else if (eventType == 'group_announcement_updated') {
        final groupId = data['groupId'] as String?;
        if (groupId != null && groupId == currentChatId) {
          _getGroupInfo();
        }
      } else if (eventType == 'new_comment') {
        print('💬 [WS] 收到新评论: postId=${data['postId']}');
        _timelineRefreshNotifier.value++;
        _lastCommentPostId.value = data['postId'] ?? '';
        _commentRefreshNotifier.value++;
      } else if (eventType == 'new_like') {
        print('❤️ [WS] 收到新点赞: postId=${data['postId']}');
        _timelineRefreshNotifier.value++;
      } else if (eventType == 'message_ack') {
        final clientMsgId = data['clientMsgId'] ?? '';
        final msgId = data['msgId'] ?? '';
        print('✅ [WS] 收到 ACK: clientMsgId=$clientMsgId msgId=$msgId');
        _handleMessageAck(clientMsgId, msgId);
      } else if (eventType == 'typing') {
        final senderId = data['senderId'] as String?;
        final senderName = data['senderName'] as String?;
        print('⌨️ [WS] 对方正在输入: $senderName ($senderId)');
        if (senderId != null && senderId != myUserId) {
          setState(() {
            _typingUserName = (senderId == currentChatId) ? (senderName ?? '') : '';
          });
        }
      } else if (eventType == 'friend_request') {
        print('👤 [WS] 收到好友请求: $data');
        _loadFriendRequests();
      } else if (eventType == 'friend_accepted') {
        print('👤 [WS] 好友请求被接受: $data');
        _loadConversations();
        _loadFriendRequests();
      } else if (eventType == 'conversation_updated') {
        print('🔄 [WS] 会话更新: $data');
        _loadConversations();
      } else if (eventType == 'read_receipt') {
        final convId = data['conversationId'] as String?;
        final readAt = data['readAt'] as String?;
        print('👁️ [WS] 收到已读回执: conv=$convId readAt=$readAt');
        if (convId != null && convId == currentChatId) {
          setState(() {
            for (int i = 0; i < messages.length; i++) {
              if (!messages[i].isMe) continue;
              messages[i] = messages[i].copyWith(read: true, readAt: readAt);
            }
          });
        }
      } else if (eventType == 'message_revoked') {
        final msgId = data['msgId'] as String?;
        final senderName = data['senderName'] as String? ?? '某人';
        final convId = data['conversationId'] as String?;
        print('↩️ [WS] 消息被撤回: $msgId by $senderName');
        if (convId == null || convId == currentChatId) {
          setState(() {
            messages.removeWhere((m) => m.msgId == msgId);
            messages.add(UiMessage({
              'type': 'system',
              'body': '$senderName 撤回了一条消息',
              'isMe': false,
              'time': data['revokedAt'] ?? '',
            }));
          });
        }
      } else if (eventType == 'message_deleted') {
        final msgId = data['msgId'] as String?;
        final convId = data['conversationId'] as String?;
        print('🗑️ [WS] 消息被删除: $msgId');
        if (convId == null || convId == currentChatId) {
          setState(() {
            messages.removeWhere((m) => m.msgId == msgId);
          });
        }
      } else if (eventType == 'message_edited') {
        final msgId = data['msgId'] as String?;
        final content = data['content'] as String?;
        final convId = data['conversationId'] as String?;
        print('📝 [WS] 消息被编辑: $msgId');
        if ((convId == null || convId == currentChatId) && msgId != null && content != null) {
          setState(() {
            for (int i = 0; i < messages.length; i++) {
              if (messages[i].msgId == msgId) {
                messages[i] = messages[i].copyWith(body: content, edited: true);
              }
            }
          });
        }
      } else if (eventType == 'user_status') {
        final uid = data['userId'] as String?;
        final online = data['online'] as bool?;
        if (uid != null && online != null) {
          setState(() {
            for (var c in contacts) {
              if (c['userId'] == uid || c['id'] == uid) {
                c['online'] = online;
              }
            }
          });
        }
      } else if (eventType == 'disconnect') {
        final reason = data['reason'] ?? 'unknown';
        print('🔌 [WS] 被服务器断开: $reason');
        _wsClosing = true;
        socket?.sink.close();
        if (!mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (reason == 'server_restart') {
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                title: const Text('服务器维护'),
                content: const Text('服务器正在重启，请稍后重试。'),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _connectWebSocket();
                    },
                    child: const Text('重新连接'),
                  ),
                ],
              ),
            );
          } else if (reason == 'session_replaced') {
            myToken = '';
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                title: const Text('登录冲突'),
                content: const Text('账号已在其他设备登录。'),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleLogout();
                    },
                    child: const Text('确定'),
                  ),
                ],
              ),
            );
          } else {
            myToken = '';
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                title: const Text('连接被断开'),
                content: Text('原因: ${_disconnectReasonText(reason)}'),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleLogout();
                    },
                    child: const Text('确定'),
                  ),
                ],
              ),
            );
          }
        });
      } else if (eventType == 'error') {
        final reason = data['reason'] ?? '';
        print('❌ [WS] 服务器错误: $reason');
        _wsClosing = true;
        socket?.sink.close();
        if (!mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (reason == 'banned' || reason.startsWith('account is banned')) {
            myToken = '';
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('账号被封禁'),
                content: const Text('你的账号已被封禁，无法使用此服务。'),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleLogout();
                    },
                    child: const Text('确定'),
                  ),
                ],
              ),
            );
          } else if (reason == 'token revoked') {
            myToken = '';
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('登录已过期'),
                content: const Text('登录状态已失效，请重新登录。'),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleLogout();
                    },
                    child: const Text('确定'),
                  ),
                ],
              ),
            );
          } else if (reason == 'too many sessions') {
            myToken = '';
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('设备数超限'),
                content: const Text('登录设备数量已达上限，请在其他设备上退出后再试。'),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleLogout();
                    },
                    child: const Text('确定'),
                  ),
                ],
              ),
            );
          }
        });
      }
    } catch (e) {
      print('Failed to parse socket message: $e');
    }
  }

  void _handleNewMessage(Map<String, dynamic> data) {
    // 后端发送的是扁平结构，不是嵌套的 data.message
    print('🏠 [WS] _handleNewMessage data: $data');
    final senderId = data['senderId'] as String?;
    final targetId = data['targetId'] as String?;
    final chatType = data['chatType'] as String? ?? 'PRIVATE';
    final content = data['content'] as String?;
    final msgId = data['msgId'] as String?;
    final createdAt = data['createdAt'] as String?;
    final conversationId = data['conversationId'] as String?;
    if (senderId == null || content == null) return;

    // 判断是否属于当前聊天（优先用 conversationId）
    bool isCurrentChat = false;
    if (conversationId != null && conversationId.isNotEmpty) {
      isCurrentChat = (conversationId == currentChatId);
    } else if (chatType == 'PRIVATE') {
      isCurrentChat = (senderId == currentChatId || targetId == currentChatId);
    } else if (chatType == 'GROUP') {
      isCurrentChat = (targetId == currentChatId);
    }
    print('🏠 [WS] new_message: sender=$senderId target=$targetId conv=$conversationId currentChat=$currentChatId isCurrent=$isCurrentChat');

    if (isCurrentChat) {
      // 解析content字段
      Map<String, dynamic> contentData = {};
      if (content.isNotEmpty) {
        try {
          contentData = jsonDecode(content);
        } catch (e) {
          contentData = {'body': content};
        }
      }

      // Extract sender name and avatar from sender object if available
      String senderName = data['senderName'] as String? ?? '';
      String senderAvatar = '';
      final sender = data['sender'] as Map?;
      if (sender != null) {
        if (senderName.isEmpty) senderName = sender['name'] as String? ?? '';
        senderAvatar = sender['avatar'] as String? ?? '';
      }

      final editedAt = data['editedAt'];
      final msgData = {
        'msgId': msgId ?? '',
        'senderId': senderId,
        'receiverId': targetId,
        'chatType': chatType,
        'content': content,
        'createdAt': createdAt,
        'isMe': senderId == myUserId,
        'senderName': senderName,
        'senderAvatar': senderAvatar,
        'edited': editedAt is String && editedAt.isNotEmpty,
        'type': contentData['type'] ?? 'message',
        'reply': contentData['reply'] ?? {},
        'mentions': contentData['mentions'] ?? [],
        'body': contentData['body'] is String && (contentData['body'] as String).isNotEmpty
            ? contentData['body']
            : contentData['names'] is List && (contentData['names'] as List).isNotEmpty
                ? (contentData['names'] as List).first.toString()
                : contentData['files'] is List && (contentData['files'] as List).isNotEmpty
                    ? '[文件]'
                    : content,
        'files': contentData['files'] ?? [],
        'mimes': contentData['mimes'] ?? [],
        'names': contentData['names'] ?? [],
      };

      setState(() {
        messages.add(UiMessage.fromServerMessage(msgData));
      });
      _messageRefreshNotifier.value++;
    }

    // 窗口不在前台或收到非当前对话消息时弹通知
    if (_isAppActive && isCurrentChat) {
      // 用户正在看这个对话，不弹
    } else {
      _sendNotification(data, chatType, content, conversationId);
    }

    // 刷新会话列表
    if (!mounted) return;
    _loadConversations();
  }

  String _previewContent(String content, [int maxLen = 80]) {
    final clean = content.replaceAll(RegExp(r'[\r\n]+'), ' ');
    return clean.length > maxLen ? '${clean.substring(0, maxLen)}...' : clean;
  }

  void _handleGroupDestroyed(Map<String, dynamic> data) {
    final gid = data['groupId'];
    if (gid == null) return;
    setState(() {
      contacts.removeWhere((c) => c['convId'] == gid || c['targetId'] == gid);
      if (gid == currentChatId) {
        currentChatId = '';
        currentChatName = '';
        currentChatType = 'PRIVATE';
        messages.clear();
      }
    });
  }

  void _sendNotification(Map<String, dynamic> data, String chatType, String content, String? conversationId) {
    final senderName = (data['sender'] is Map) ? (data['sender'] as Map)['name'] as String? : null;
    String title;
    String body;
    if (chatType == 'GROUP') {
      final groupName = currentChatName.isNotEmpty ? currentChatName : '群聊';
      title = groupName;
      body = '${senderName ?? '未知'}: ${_previewContent(content)}';
    } else {
      title = senderName ?? '消息';
      body = _previewContent(content);
    }
    _notificationService.showMessageNotification(
      title: title,
      body: body,
      conversationId: conversationId,
      chatType: chatType,
    );
  }

  void _handleMessageAck(String clientMsgId, String msgId) {
    final idx = _pendingAcks.remove(clientMsgId);
    if (idx != null && idx < messages.length) {
      setState(() {
        messages[idx] = messages[idx].copyWith(sending: false, failed: false);
      });
      _messageRefreshNotifier.value++;
      _chatPageKey.currentState?.scrollToBottom();
    }
  }

  List<Map<String, dynamic>> _parseMentions(String text) {
    final regex = RegExp(r'@(\S+)');
    final matches = regex.allMatches(text);
    if (matches.isEmpty) return [];
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final m in matches) {
      final name = m.group(1)!;
      if (seen.add(name)) result.add({'name': name});
    }
    return result;
  }

  String _buildContent(String text, List<Map<String, dynamic>> mentions) {
    if (mentions.isEmpty) return text;
    try {
      final parsed = jsonDecode(text);
      if (parsed is Map) {
        parsed['mentions'] = mentions;
        return jsonEncode(parsed);
      }
    } catch (_) {}
    return jsonEncode({'body': text, 'mentions': mentions});
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    // 解析 @mentions
    final mentions = _parseMentions(text);

    // 解析 JSON 内容，提取 body/files/mimes/names/reply
    String body = text;
    List<String> files = [];
    List<String> mimes = [];
    List<String> names = [];
    Map<String, dynamic>? replyData;
    try {
      final parsed = jsonDecode(text);
      if (parsed is Map) {
        body = parsed['body'] is String ? parsed['body'] : '';
        if (parsed['files'] != null) {
          files = List<String>.from(parsed['files'].map((e) => e.toString()));
        }
        if (parsed['mimes'] != null) {
          mimes = List<String>.from(parsed['mimes'].map((e) => e.toString()));
        }
        if (parsed['names'] != null) {
          names = List<String>.from(parsed['names'].map((e) => e.toString()));
        }
        if (parsed['reply'] is Map) {
          replyData = Map<String, dynamic>.from(parsed['reply']);
        }
      }
    } catch (_) {}

    // 生成 clientMsgId 用于 ACK 匹配（递增序号确保唯一）
    _clientMsgSeq++;
    final clientMsgId = '${DateTime.now().millisecondsSinceEpoch}_$_clientMsgSeq';

    // 构建发送内容（含 mentions）
    final content = _buildContent(text, mentions);

    // 创建 UiMessage 对象（发送中状态）
    final uiMessage = UiMessage.create(
      body: body,
      isMe: true,
      senderId: myUserId,
      senderName: myUserName,
      time: DateTime.now().toIso8601String(),
      chatType: currentChatType,
      sending: true,
      failed: false,
      files: files,
      mimes: mimes,
      names: names,
      mentions: mentions,
      reply: replyData,
    );

    // 乐观更新：立即显示发送的消息
    final msgIndex = messages.length;
    setState(() {
      messages.add(uiMessage);
    });
    _messageRefreshNotifier.value++;

    // 通过 WebSocket 发送，等待 ACK，失败时降级到 HTTP
    if (socket != null) {
      _pendingAcks[clientMsgId] = msgIndex;
      try {
        socket!.sink.add(jsonEncode({
          'event': 'message',
          'data': {
            'clientMsgId': clientMsgId,
            'conversationId': currentChatId,
            'content': content,
          },
        }));
        print('🏠 [MainWindow] 消息已通过 WS 发送, clientMsgId=$clientMsgId');

        // 超时检测
        Timer? ackTimer;
        ackTimer = Timer(const Duration(seconds: _ackTimeoutSeconds), () {
          _pendingTimers.remove(ackTimer);
          if (!mounted) return;
          if (_pendingAcks.containsKey(clientMsgId)) {
            _pendingAcks.remove(clientMsgId);
            _sendViaHttp(content, msgIndex);
          }
        });
        _pendingTimers.add(ackTimer);
      } catch (e) {
        print('🏠 [MainWindow] WS 发送失败: $e，降级到 HTTP');
        _pendingAcks.remove(clientMsgId);
        _sendViaHttp(content, msgIndex);
      }
    } else {
      _sendViaHttp(content, msgIndex);
    }
  }

  Future<void> _sendViaHttp(String text, int msgIndex) async {
    print('🏠 [MainWindow] HTTP 降级发送消息');
    bool success = false;
    for (int attempt = 0; attempt < 3; attempt++) {
      if (!mounted) return;
      final response = await _apiRequest('POST', '/api/messages', body: {
        'conversationId': currentChatId,
        'content': text,
        'messageType': 'TEXT',
      });
      if (response != null && response.statusCode == 200) {
        success = true;
        if (msgIndex < messages.length) {
          setState(() {
            messages[msgIndex] = messages[msgIndex].copyWith(sending: false, failed: false);
          });
        }
        _chatPageKey.currentState?.scrollToBottom();
        break;
      } else {
        if (attempt < 2) await Future.delayed(const Duration(seconds: 3));
      }
    }
    if (!success && mounted && msgIndex < messages.length) {
      setState(() {
        messages[msgIndex] = messages[msgIndex].copyWith(sending: false, failed: true);
      });
    }
  }

  void _sendTyping() {
    if (socket != null && currentChatId.isNotEmpty) {
      try {
        socket?.sink.add(jsonEncode({
          'event': 'typing',
          'data': {'targetId': currentChatId},
        }));
      } catch (_) {}
    }
  }

  void _forwardMessage(String text) {
    final selfConvs = contacts.where((c) => (c['convId'] ?? c['id'] ?? '') != currentChatId).toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('转发到...'),
        content: SizedBox(
          width: 300, height: 400,
          child: selfConvs.isEmpty
            ? const Center(child: Text('没有可转发的会话'))
            : ListView.builder(
                itemCount: selfConvs.length,
                itemBuilder: (c, i) {
                  final conv = selfConvs[i];
                  return ListTile(
                    leading: CircleAvatar(child: Text((conv['name'] as String? ?? '?')[0])),
                    title: Text(conv['name'] ?? ''),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final targetConvId = conv['convId'] ?? conv['id'] ?? '';
                      try {
                        final response = await _apiRequest('POST', '/api/messages', body: {
                          'conversationId': targetConvId,
                          'content': text,
                          'messageType': 'TEXT',
                        });
                        if (mounted && response != null && response.statusCode == 200) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已转发到 ${conv['name']}')));
                        }
                      } catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('转发失败: $e')));
                      }
                    },
                  );
                },
              ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        ],
      ),
    );
  }

  String _disconnectReasonText(String reason) {
    switch (reason) {
      case 'server_restart':
        return '服务器正在重启';
      case 'session_replaced':
        return '账号在其他设备登录';
      case 'token revoked':
        return '登录状态已失效';
      case 'too many sessions':
        return '设备数超限';
      case 'banned':
        return '账号被封禁';
      default:
        return reason;
    }
  }

  void _handleLogout() {
    final chatState = Provider.of<ChatState>(context, listen: false);
    chatState.logout(); // 清除 ChatState
    
    _wsClosing = true;
    _socketSubscription?.cancel();
    _socketSubscription = null;
    socket?.sink.close();
    socket = null;
    _wsClosing = false;
    
    setState(() {
      myUserId = '';
      myUserName = '';
      myFriendCode = '';
      myToken = '';
      currentChatId = '';
      currentChatName = '';
      currentChatType = 'PRIVATE';
      _showServerSelect = true;
      _showRegister = false;
      contacts.clear();
      messages.clear();
    });
    
    _clearTokenFromStorage();
  }
  
  Future<void> _clearTokenFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      await prefs.remove('serverUrl');
      print('✅ Token和服务器地址已从本地存储清除');
    } catch (e) {
      print('❌ 清除token失败: $e');
    }
  }

  Future<void> _loadConversations() async {
    print('🏠 [MainWindow] 开始加载会话列表');
    final response = await _apiRequest('GET', '/api/conversations');
    if (!mounted) return;
    if (response == null || response.statusCode != 200) {
      print('🏠 [MainWindow] 加载会话列表失败: ${response?.statusCode}');
      return;
    }

    final data = _unwrapResponse(response);
    print('🏠 [MainWindow] 会话列表加载成功: ${data.length} 条');
    setState(() {
      contacts.clear();
      for (var item in data) {
        final peer = item['peer'];
        final targetId = peer != null ? peer['id'] : item['targetId'];
        if (targetId == myUserId) {
          print('🏠 [MainWindow] 跳过自己的会话: $targetId');
          continue;
        }

        final lastMessage = item['lastMessage'];
        contacts.add({
          'id': item['id'],
          'convId': item['id'],
          'userId': peer != null ? peer['id'] : (item['userId'] ?? item['targetId']),
          'type': item['type'] ?? 'PRIVATE',
          'targetId': targetId,
          'name': peer != null ? peer['name'] : item['name'],
          'avatar': peer != null ? (peer['avatar'] ?? '') : (item['avatar'] ?? ''),
          'lastMsgContent': lastMessage != null ? lastMessage['content'] : (item['lastMsgContent'] ?? ''),
          'lastMsgTime': lastMessage != null ? lastMessage['createdAt'] : (item['lastMsgTime'] ?? ''),
          'online': false,
          'pinned': item['pinned'] ?? false,
          'muted': item['muted'] ?? false,
          'unreadCount': item['unreadCount'] ?? 0,
          'updatedAt': item['updatedAt'] ?? '',
        });
      }
      print('🏠 [MainWindow] 过滤后会话列表: ${contacts.length} 条');
    });
  }

  Future<void> _togglePin(String convId) async {
    final current = contacts.where((c) => c['convId'] == convId).firstOrNull;
    if (current == null) return;
    final newPinned = current['pinned'] != true;
    final response = await _apiRequest('PATCH', '/api/conversations/$convId', body: {
      'pinned': newPinned,
    });
    if (response != null && response.statusCode == 200) {
      _loadConversations();
    }
  }

  Future<void> _toggleMute(String convId) async {
    final current = contacts.where((c) => c['convId'] == convId).firstOrNull;
    if (current == null) return;
    final newMuted = current['muted'] != true;
    final response = await _apiRequest('PATCH', '/api/conversations/$convId', body: {
      'muted': newMuted,
    });
    if (response != null && response.statusCode == 200) {
      _loadConversations();
    }
  }

  Future<void> _markAsRead(String convId) async {
    try {
      final response = await _apiRequest('PATCH', '/api/conversations/$convId', body: {
        'unread': 0,
      });
      if (response == null || response.statusCode != 200) {
        print('标记已读失败: ${response?.statusCode}');
        return;
      }
      // 更新本地未读数
      setState(() {
        for (var c in contacts) {
          if (c['convId'] == convId) {
            c['unreadCount'] = 0;
            break;
          }
        }
      });
    } catch (e) {
      print('标记已读失败: $e');
    }
  }

  Future<void> _loadHistory(String targetId, String chatType, {bool more = false}) async {
    if (_isLoadingHistory) return;
    _isLoadingHistory = true;

    final oldestId = messages.isNotEmpty ? messages.first.msgId : '';
    final limit = more ? 30 : 50;
    var path = '/api/messages/$targetId?limit=$limit';
    if (more && oldestId.isNotEmpty) path += '&lastId=$oldestId';

    print('🏠 [MainWindow] 加载历史消息: $targetId, more=$more, path=$path');
    final response = await _apiRequest('GET', path);
    if (response == null || response.statusCode != 200) {
      _isLoadingHistory = false;
      return;
    }

    final data = _unwrapResponse(response);
    print('🏠 [MainWindow] 历史消息加载成功: ${data.length} 条');
    setState(() {
      if (!more) messages.clear();
      final parsed = <UiMessage>[];
      for (var msg in data) {
        final sender = msg['sender'] ?? {};
        final senderAvatar = sender is Map ? sender['avatar'] as String? ?? '' : '';
        
        Map<String, dynamic> contentData = {};
        final content = msg['content'];
        
        if (content is String && content.isNotEmpty) {
          try {
            contentData = jsonDecode(content);
          } catch (e) {
            contentData = {'body': content};
          }
        } else if (content is Map) {
          contentData = Map<String, dynamic>.from(content);
        } else if (content != null) {
          contentData = {'body': content.toString()};
        }
        
        final editedAt = msg['editedAt'];
        parsed.add(UiMessage.fromServerMessage({
          'msgId': msg['id'] ?? '',
          'senderId': msg['senderId'],
          'receiverId': msg['receiverId'] ?? targetId,
          'chatType': chatType,
          'content': msg['content'],
          'createdAt': msg['createdAt'],
          'isMe': msg['senderId'] == myUserId,
          'senderName': sender is Map ? sender['name'] ?? 'Unknown' : 'Unknown',
          'senderAvatar': senderAvatar,
          'edited': editedAt is String && editedAt.isNotEmpty,
          'type': contentData['type'] ?? 'message',
          'reply': contentData['reply'] ?? {},
          'mentions': contentData['mentions'] ?? [],
          'body': contentData['body'] is String && (contentData['body'] as String).isNotEmpty
              ? contentData['body']
              : contentData['names'] is List && (contentData['names'] as List).isNotEmpty
                  ? (contentData['names'] as List).first.toString()
                  : contentData['files'] is List && (contentData['files'] as List).isNotEmpty
                      ? '[文件]'
                      : msg['content']?.toString() ?? '',
          'files': contentData['files'] ?? [],
          'mimes': contentData['mimes'] ?? [],
          'names': contentData['names'] ?? [],
        }));
      }
      if (more) {
        messages.insertAll(0, parsed.reversed);
      } else {
        messages.addAll(parsed);
      }
      _hasMoreHistory = parsed.length >= limit;
    });
    _isLoadingHistory = false;
    _messageRefreshNotifier.value++;
  }

  void _loadMoreHistory() {
    _loadHistory(currentChatId, currentChatType, more: true);
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;
  }

  void _onNotificationTap(String? payload) {
    if (payload == null || payload.isEmpty) return;
    final parts = payload.split(':');
    final chatType = parts.length >= 2 ? parts[0] : 'PRIVATE';
    final conversationId = parts.length >= 2 ? parts.sublist(1).join(':') : payload;
    if (conversationId.isEmpty) return;
    if (mounted) {
      setState(() {
        currentChatId = conversationId;
        currentPage = 0;
        currentChatType = chatType;
      });
      _loadHistory(currentChatId, currentChatType);
      _loadConversations();
      _messageRefreshNotifier.value++;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatState>(
      builder: (context, chatState, child) {
        print('🏠 [MainWindow] build 被调用');
        print('🏠 [MainWindow] myUserId: "${chatState.myUserId}"');
        print('🏠 [MainWindow] myUserId.isEmpty: ${chatState.myUserId.isEmpty}');
        print('🏠 [MainWindow] serverUrl: "${chatState.serverUrl}"');

        return Scaffold(
          body: Stack(
            children: [
              // 主内容区
              Column(
                children: [
                  // 内容主体区
                  Expanded(
                    child: chatState.myUserId.isEmpty
                        ? _buildAuthScreen()
                        : _buildMainContent(),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuthScreen() {
    if (_showServerSelect) {
      return ServerSelectPage(
        onServerConfirmed: (url) {
          setState(() {
            serverUrl = url;
            _showServerSelect = false;
          });
        },
      );
    } else if (_showRegister) {
      return RegisterPage(
        onRegister: (name, password, onDone) async {
          try {
              final response = await http.post(
                Uri.parse('$serverUrl/api/auth/register'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'name': name, 'password': password}),
              ).timeout(const Duration(seconds: 15));

              if (response.statusCode == 201) {
                final loginResponse = await http.post(
                  Uri.parse('$serverUrl/api/auth/login'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({'name': name, 'password': password}),
                ).timeout(const Duration(seconds: 15));

              if (loginResponse.statusCode == 200) {
                final resp = jsonDecode(loginResponse.body);
                final user = resp['success'] == true ? resp['data'] : resp;
                if (mounted) {
                  setState(() {
                    _showRegister = false;
                  });
                  _handleLoginDone(user, serverUrl);
                }
              }
            } else {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('注册失败: ${response.body}')),
                );
              }
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('注册异常: $e')),
              );
            }
          } finally {
            onDone();
          }
        },
        onBackToLogin: () {
          setState(() {
            _showRegister = false;
          });
        },
      );
    } else {
      return LoginPage(
        serverUrl: serverUrl,
        onLoginSuccess: (user, url) {
          _handleLoginDone(user, url);
        },
        onGoToRegister: () {
          setState(() {
            _showRegister = true;
          });
        },
      );
    }
  }

  Widget _buildMainContent() {
    if (isMobile) {
      return _buildMobileLayout();
    } else {
      return _buildDesktopLayout();
    }
  }

  Widget _buildDesktopLayout() {
    final cs = Provider.of<ChatState>(context, listen: false);
    return Row(
      children: [
        // 左侧边栏
        SideBar(
          myUserId: myUserId,
          myUserName: myUserName,
          myFriendCode: myFriendCode,
          myAvatar: myAvatar,
          myBio: myBio,
          myRole: myRole,
          serverUrl: serverUrl,
          currentPage: currentPage,
          onPageChanged: (index) {
            if (index == 3) {
              _showDeviceManage();
              return;
            }
            if (index == 4) {
              _showAdminPanel();
              return;
            }
            setState(() {
              currentPage = index;
            });
          },
          onLogout: _handleLogout,
          onDeviceManage: _showDeviceManage,
        ),
        // 右侧内容区
        Expanded(
          child: Stack(
            children: [
              // 聊天页面 (tab 0)
              Offstage(
                offstage: currentPage != 0,
                child: Row(
                  children: [
                    SizedBox(
                      width: 280,
                      child: ContactList(
                        modelData: contacts,
                        myFriendCode: myFriendCode,
                        currentId: currentChatId,
                        themeMode: cs.themeMode,
                        serverUrl: serverUrl,
                        onPinToggle: _togglePin,
                        onMuteToggle: _toggleMute,
                        onUserSelected: (id, name, contact) {
                          print('🏠 [MainWindow] 选择联系人: $id, $name');
                          setState(() {
                            currentChatId = id;
                            currentChatName = name;
                            currentChatType = contact['type'] ?? 'PRIVATE';
                            messages.clear();
                          });
                          _loadHistory(id, contact['type'] ?? 'PRIVATE');
                          _markAsRead(contact['convId']);
                        },
                        onSearch: _showSearchDialog,
                        onAddContact: _showAddContactDialog,
                        onFriendRequests: _showFriendRequestsDialog,
                        onJoinGroup: _showJoinGroupDialog,
                        onCreateGroup: _showCreateGroupDialog,
                        onLogout: _handleLogout,
                        onToggleTheme: () {
                          cs.cycleThemeMode();
                        },
                        friendRequestCount: _friendRequestCount,
                      ),
                    ),
                    Expanded(
                      child: currentChatId.isEmpty
                          ? const Center(child: Text('请选择聊天'))
                          : ChatPage(
                              key: _chatPageKey,
                              chatId: currentChatId,
                              chatName: currentChatName,
                              modelData: messages,
                              chatType: currentChatType,
                              serverUrl: serverUrl,
                              token: myToken,
                              currentUserId: myUserId,
                              onSendMessage: (text) {
                                _sendMessage(text);
                              },
                              onOpenGroupManage: _showGroupManageDialog,
                              onTyping: _sendTyping,
                              onForward: _forwardMessage,
                              typingUserName: _typingUserName,
                              refreshNotifier: _messageRefreshNotifier,
                              onLoadMore: _loadMoreHistory,
                              hasMore: _hasMoreHistory,
                              isLoadingHistory: _isLoadingHistory,
                              onOpenPrivateChat: _openPrivateChat,
                            ),
                     ),
                   ],
                ),
              ),
              // Timeline 页面 (tab 1) - 始终保持 mounted
              Offstage(
                offstage: currentPage != 1,
                child: _cachedTimelinePage ??= TimelinePage(
                  key: _timelineKey,
                  service: TimelineService(serverUrl: serverUrl, token: myToken),
                  currentUserId: myUserId,
                  serverUrl: serverUrl,
                  refreshNotifier: _timelineRefreshNotifier,
                  commentRefreshNotifier: _commentRefreshNotifier,
                  lastCommentPostId: _lastCommentPostId,
                ),
              ),
              // 个人资料页面 (tab 2)
              Offstage(
                offstage: currentPage != 2,
                child: ProfileEditPage(
                  myUserId: myUserId,
                  myUserName: myUserName,
                  myFriendCode: myFriendCode,
                  myAvatar: myAvatar,
                  myBio: myBio,
                  serverUrl: serverUrl,
                  token: myToken,
                  updateProfile: (data, callback) async {
                    try {
                      final response = await http.patch(
                        Uri.parse('$serverUrl/api/auth/profile'),
                        headers: {
                          'Content-Type': 'application/json',
                          'Authorization': 'Bearer $myToken',
                        },
                        body: jsonEncode(data),
                      ).timeout(const Duration(seconds: 15));

                      if (response.statusCode == 200) {
                        final raw = jsonDecode(response.body);
                        final result = raw is Map && raw.containsKey('success') ? (raw['data'] ?? raw) : raw;
                        setState(() {
                          myUserName = result['name'] ?? myUserName;
                          myBio = result['bio'] ?? myBio;
                          myAvatar = result['avatar'] ?? myAvatar;
                        });
                        final cs = Provider.of<ChatState>(context, listen: false);
                        cs.myUserName = myUserName;
                        callback(true, result);
                      } else {
                        callback(false, null);
                      }
                    } catch (e) {
                      callback(false, null);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout() {
    final cs = Provider.of<ChatState>(context, listen: false);
    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: IndexedStack(
        index: currentPage < 3 ? currentPage : 0,
        children: [
          _buildMobileContactList(cs),
          _buildMobileTimeline(),
          ProfileEditPage(
            myUserId: myUserId,
            myUserName: myUserName,
            myFriendCode: myFriendCode,
            myAvatar: myAvatar,
            myBio: myBio,
            serverUrl: serverUrl,
            token: myToken,
            updateProfile: (data, callback) async {
              try {
                final response = await http.patch(
                  Uri.parse('$serverUrl/api/auth/profile'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $myToken',
                  },
                  body: jsonEncode(data),
                ).timeout(const Duration(seconds: 15));

                if (response.statusCode == 200) {
                  final raw = jsonDecode(response.body);
                  final result = raw is Map && raw.containsKey('success') ? (raw['data'] ?? raw) : raw;
                  setState(() {
                    myUserName = result['name'] ?? myUserName;
                    myBio = result['bio'] ?? myBio;
                    myAvatar = result['avatar'] ?? myAvatar;
                  });
                  final cs = Provider.of<ChatState>(context, listen: false);
                  cs.myUserName = myUserName;
                  callback(true, result);
                } else {
                  callback(false, null);
                }
              } catch (e) {
                callback(false, null);
              }
            },
          ),
        ],
      ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentPage < 3 ? currentPage : 0,
        onTap: _handleMobileNav,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: '聊天'),
          BottomNavigationBarItem(icon: Icon(Icons.dynamic_feed), label: '动态'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: '我的'),
          BottomNavigationBarItem(icon: Icon(Icons.more_horiz), label: '更多'),
        ],
      ),
    );
  }

  void _handleMobileNav(int i) {
    if (i == 3) {
      _showMobileMoreMenu();
      return;
    }
    setState(() => currentPage = i);
  }

  void _showMobileMoreMenu() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.devices),
              title: const Text('设备管理'),
              onTap: () {
                Navigator.pop(ctx);
                _showDeviceManage();
              },
            ),
            if (myRole == 'admin')
              ListTile(
                leading: const Icon(Icons.admin_panel_settings),
                title: const Text('管理面板'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showAdminPanel();
                },
              ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.logout, color: AppColors.error(context)),
              title: Text('退出登录', style: TextStyle(color: AppColors.error(context))),
              onTap: () {
                Navigator.pop(ctx);
                _handleLogout();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileContactList(ChatState cs) {
    return ContactList(
      modelData: contacts,
      myFriendCode: myFriendCode,
      currentId: currentChatId,
      isMobile: true,
      themeMode: cs.themeMode,
      serverUrl: serverUrl,
      onPinToggle: _togglePin,
      onMuteToggle: _toggleMute,
      onUserSelected: (id, name, contact) async {
        final chatType = contact['type'] ?? 'PRIVATE';
        setState(() {
          currentChatId = id;
          currentChatName = name;
          currentChatType = chatType;
          messages.clear();
        });
        await _loadHistory(id, chatType);
        if (!mounted) return;
        _markAsRead(contact['convId']);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatPage(
              chatId: id,
              chatName: name,
              modelData: messages,
              chatType: chatType,
              isMobile: true,
              serverUrl: serverUrl,
              token: myToken,
              currentUserId: myUserId,
              onSendMessage: (text) {
                _sendMessage(text);
              },
              onOpenGroupManage: _showGroupManageDialog,
              onTyping: _sendTyping,
              onForward: _forwardMessage,
              typingUserName: _typingUserName,
              refreshNotifier: _messageRefreshNotifier,
              onLoadMore: _loadMoreHistory,
              hasMore: _hasMoreHistory,
              isLoadingHistory: _isLoadingHistory,
              onOpenPrivateChat: _openPrivateChat,
            ),
          ),
        );
        // 触发 ChatPage 刷新，确保新页面滚到底
        Future.microtask(() => _messageRefreshNotifier.value++);
      },
      onSearch: _showSearchDialog,
      onAddContact: _showAddContactDialog,
      onFriendRequests: _showFriendRequestsDialog,
      onJoinGroup: _showJoinGroupDialog,
      onCreateGroup: _showCreateGroupDialog,
      onLogout: () {
        _handleLogout();
      },
      onToggleTheme: () {
        cs.cycleThemeMode();
      },
      friendRequestCount: _friendRequestCount,
    );
  }

  Widget _buildMobileTimeline() {
    return _cachedTimelinePage ??= TimelinePage(
      key: _timelineKey,
      service: TimelineService(serverUrl: serverUrl, token: myToken),
      currentUserId: myUserId,
      serverUrl: serverUrl,
      refreshNotifier: _timelineRefreshNotifier,
      commentRefreshNotifier: _commentRefreshNotifier,
      lastCommentPostId: _lastCommentPostId,
    );
  }

  void _showSearchDialog() {
    showSearch(context: context, delegate: _MoMoTalkSearchDelegate(
      serverUrl: serverUrl,
      token: myToken,
      onUserSelected: (uid, name) {
        if (mounted) {
          setState(() {
            currentChatId = uid;
            currentChatName = name;
            currentChatType = 'PRIVATE';
            messages.clear();
          });
          _loadHistory(uid, 'PRIVATE');
        }
      },
    ));
  }

  void _openPrivateChat(String userId, String userName) {
    final existing = contacts.where((c) => c['userId'] == userId || c['targetId'] == userId).firstOrNull;
    if (existing != null) {
      final convId = existing['convId'] ?? userId;
      setState(() {
        currentChatId = convId;
        currentChatName = existing['name'] ?? userName;
        currentChatType = 'PRIVATE';
        messages.clear();
      });
      _loadHistory(convId, 'PRIVATE');
      _markAsRead(convId);
    } else {
      setState(() {
        currentChatId = userId;
        currentChatName = userName;
        currentChatType = 'PRIVATE';
        messages.clear();
      });
      _loadHistory(userId, 'PRIVATE');
    }
  }

  void _showAddContactDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppColors.primary(context), width: 1),
        ),
        title: Text(
          '添加好友',
          style: TextStyle(
            color: AppColors.onSurface(context),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: '输入好友邀请码',
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.primary(context), width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.onSurfaceVariant(context),
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              final friendCode = controller.text.trim();
              if (friendCode.isEmpty) return;

              try {
                final response = await http.post(
                  Uri.parse('$serverUrl/api/friends/request'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $myToken',
                  },
                  body: jsonEncode({'friendCode': friendCode}),
                ).timeout(const Duration(seconds: 15));
                if (mounted) Navigator.pop(context);
                if (response.statusCode == 200) {
                  print('🏠 [MainWindow] 好友请求已发送');
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('好友请求已发送，等待对方确认')),
                    );
                  }
                } else {
                  final err = jsonDecode(response.body);
                  final msg = err['error']?['message'] ?? '请求失败';
                  print('🏠 [MainWindow] 好友请求失败: ${response.body}');
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$msg')),
                    );
                  }
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('请求异常: $e')),
                  );
                }
              }
            },
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary(context),
              backgroundColor: AppColors.surfaceVariant(context),
            ),
            child: const Text('发送请求'),
          ),
        ],
      ),
    );
  }

  int get _friendRequestCount => _friendRequests.length;

  void _loadFriendRequests() async {
    final response = await _apiRequest('GET', '/api/friends/requests');
    if (response == null || response.statusCode != 200) return;
    final data = _unwrapResponse(response);
    if (data is List) {
      setState(() => _friendRequests = data.cast<Map<String, dynamic>>());
    }
  }

  void _acceptFriendRequest(String id) async {
    final response = await _apiRequest('POST', '/api/friends/accept', body: {'requestId': id});
    if (response != null && response.statusCode == 200) {
      _loadFriendRequests();
      _loadConversations();
    }
  }

  void _rejectFriendRequest(String id) async {
    final response = await _apiRequest('POST', '/api/friends/reject', body: {'requestId': id});
    if (response != null && response.statusCode == 200) {
      _loadFriendRequests();
    }
  }

  void _showFriendRequestsDialog() {
    _loadFriendRequests();
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: AppColors.primary(context), width: 1),
          ),
          title: Row(
            children: [
              Text('好友请求', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.onSurface(context))),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.refresh, size: 20, color: AppColors.primary(context)),
                onPressed: () {
                  _loadFriendRequests();
                  setDialogState(() {});
                },
              ),
            ],
          ),
          content: SizedBox(
            width: 320,
            child: _friendRequests.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('暂无待处理的请求', style: TextStyle(color: AppColors.subtitle(context))),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: _friendRequests.length,
                  itemBuilder: (context, index) {
                    final req = _friendRequests[index];
                    return Card(
                      color: AppColors.surface(context),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary(context),
                          child: Text(
                            (req['fromUserName'] as String? ?? '?')[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        title: Text(req['fromUserName'] ?? '', style: TextStyle(color: AppColors.onSurface(context))),
                        subtitle: Text(req['createdAt'] ?? '', style: TextStyle(color: AppColors.subtitle(context), fontSize: 12)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.check_circle, color: Colors.green),
                              onPressed: () {
                                _acceptFriendRequest(req['id']);
                                setDialogState(() {});
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.cancel, color: Colors.red),
                              onPressed: () {
                                _rejectFriendRequest(req['id']);
                                setDialogState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('关闭', style: TextStyle(color: AppColors.onSurfaceVariant(context))),
            ),
          ],
        ),
      ),
    );
  }

  void _showJoinGroupDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppColors.primary(context), width: 1),
        ),
        title: Text(
          '加入群组',
          style: TextStyle(
            color: AppColors.onSurface(context),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: '输入群组邀请码',
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.primary(context), width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.onSurfaceVariant(context),
            ),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              final groupCode = controller.text.trim();
              if (groupCode.isEmpty) return;

              try {
                final response = await http.post(
                  Uri.parse('$serverUrl/api/groups/join'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $myToken',
                  },
                  body: jsonEncode({'groupCode': groupCode}),
                ).timeout(const Duration(seconds: 15));
                if (response.statusCode == 200) {
                  print('🏠 [MainWindow] 加入群组成功');
                  if (mounted) Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('加入群组成功')),
                  );
                  // 刷新联系人列表
                  _loadConversations();
                } else {
                  print('🏠 [MainWindow] 加入群组失败: ${response.body}');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('加入失败: ${response.body}')),
                  );
                }
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('加入异常: $e')),
                );
              }
            },
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary(context),
              backgroundColor: AppColors.surfaceVariant(context),
            ),
            child: const Text('加入'),
          ),
        ],
      ),
    );
  }

  void _showCreateGroupDialog() {
    showDialog(
      context: context,
      builder: (context) => CreateGroupDialog(
        friendList: contacts.where((c) => c['type'] == 'PRIVATE').toList(),
        onCreateGroup: (name, memberIds) async {
          print('🏠 [MainWindow] 创建群组: name=$name, members=$memberIds');
          if (name.isEmpty) return;

          try {
            // 按照 API 文档，发送 memberIds
            print('🏠 [MainWindow] 发送创建群组请求...');
            final response = await http.post(
              Uri.parse('$serverUrl/api/groups/create'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $myToken',
              },
              body: jsonEncode({
                'name': name,
                'memberIds': memberIds,
              }),
            ).timeout(const Duration(seconds: 15));
            print('🏠 [MainWindow] 创建群组响应状态: ${response.statusCode}');
            print('🏠 [MainWindow] 创建群组响应内容: ${response.body}');

            if (response.statusCode == 200) {
              final group = jsonDecode(response.body);
              print('🏠 [MainWindow] 创建群组成功: $group');
              
              // 先显示成功消息
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('创建群组成功')),
              );
              
              Navigator.pop(context);
              // 刷新联系人列表
              _loadConversations();
            } else {
              print('🏠 [MainWindow] 创建群组失败: ${response.body}');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('创建失败: ${response.body}')),
              );
            }
          } catch (e) {
            print('🏠 [MainWindow] 创建群组异常: $e');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('创建异常: $e')),
            );
          }
        },
      ),
    );
  }

  void _showGroupManageDialog() {
    // 先获取群组信息
    _getGroupInfo().then((groupInfo) {
      if (groupInfo == null) return;

      // 获取群成员
      _getGroupMembers().then((members) {
        showDialog(
          context: context,
          builder: (context) => GroupManageDialog(
            groupId: currentChatId,
            groupName: currentChatName,
            groupCode: groupInfo['groupCode'] ?? '',
            announcement: groupInfo['announcement'] ?? '',
            isAdmin: groupInfo['role'] == 'ADMIN' || groupInfo['role'] == 'OWNER',
            currentUserId: myUserId,
            members: members,
            onLeaveGroup: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('确认退出'),
                  content: const Text('确定要退出该群组吗？'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('退出', style: TextStyle(color: Colors.red))),
                  ],
                ),
              );
              if (confirm != true) return;
              await _leaveGroup();
              Navigator.pop(context);
            },
            onKickMember: (userId) async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('确认踢出'),
                  content: const Text('确定要踢出该成员吗？'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('踢出', style: TextStyle(color: Colors.red))),
                  ],
                ),
              );
              if (confirm != true) return;
              await _kickMember(userId);
              _getGroupMembers().then((updatedMembers) {
                Navigator.pop(context);
                _showGroupManageDialog();
              });
            },
            onDestroyGroup: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('确认解散'),
                  content: const Text('确定要解散该群组吗？此操作不可撤销！'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('解散', style: TextStyle(color: Colors.red))),
                  ],
                ),
              );
              if (confirm != true) return;
              await _destroyGroup();
              Navigator.pop(context);
            },
            onRefreshMembers: () {
              _getGroupMembers().then((updatedMembers) {
                Navigator.pop(context);
                _showGroupManageDialog();
              });
            },
            onUpdateName: (name) async {
              await _updateGroupName(name);
              _loadConversations();
            },
            onUpdateAnnouncement: (announcement) async {
              await _updateAnnouncement(announcement);
              _getGroupInfo().then((updatedInfo) {
                Navigator.pop(context);
                _showGroupManageDialog();
              });
            },
            onRoleChange: (targetUserId, newRole) async {
              try {
                final resp = await http.put(
                  Uri.parse('$serverUrl/api/groups/$currentChatId/role'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $myToken',
                  },
                  body: jsonEncode({'targetUserId': targetUserId, 'role': newRole}),
                ).timeout(const Duration(seconds: 15));
                if (resp.statusCode != 200) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('修改角色失败: ${resp.body}')),
                    );
                  }
                  return;
                }
                _getGroupMembers().then((updatedMembers) {
                  Navigator.pop(context);
                  _showGroupManageDialog();
                });
              } catch (e) {
                print('修改成员角色失败: $e');
              }
            },
          ),
        );
      });
    });
  }

  Future<Map<String, dynamic>?> _getGroupInfo() async {
    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/groups/$currentChatId'),
        headers: {'Authorization': 'Bearer $myToken'},
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final raw = jsonDecode(response.body);
        return raw is Map && raw['success'] == true ? raw['data'] : raw;
      }
    } catch (e) {
      print('获取群组信息失败: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> _getGroupMembers() async {
    try {
      final response = await http.get(
        Uri.parse('$serverUrl/api/groups/$currentChatId/members'),
        headers: {'Authorization': 'Bearer $myToken'},
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final raw = jsonDecode(response.body);
        final members = raw is Map && raw['success'] == true ? raw['data'] as List : raw;
        return members.map<Map<String, dynamic>>((member) {
          return {
            'userId': member['userId'],
            'userName': member['userName'],
            'avatar': member['avatar'] ?? '',
            'bio': member['bio'] ?? '',
            'isAdmin': member['role'] == 'ADMIN' || member['role'] == 'OWNER',
          };
        }).toList();
      }
    } catch (e) {
      print('获取群成员失败: $e');
    }
    return [];
  }

  Future<void> _updateGroupName(String name) async {
    try {
      final response = await http.patch(
        Uri.parse('$serverUrl/api/groups/$currentChatId/name'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'name': name}),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        setState(() { currentChatName = name; });
      }
    } catch (e) {
      print('更新群名称失败: $e');
    }
  }

  Future<void> _updateAnnouncement(String announcement) async {
    try {
      await http.patch(
        Uri.parse('$serverUrl/api/groups/$currentChatId/announcement'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'announcement': announcement}),
      ).timeout(const Duration(seconds: 15));
    } catch (e) {
      print('更新群公告失败: $e');
    }
  }

  Future<void> _kickMember(String userId) async {
    try {
      await http.post(
        Uri.parse('$serverUrl/api/groups/kick'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({
          'groupId': currentChatId,
          'targetUserId': userId,
        }),
      ).timeout(const Duration(seconds: 15));
      // 刷新联系人列表
      _loadConversations();
    } catch (e) {
      print('踢出成员失败: $e');
    }
  }

  Future<void> _leaveGroup() async {
    try {
      await http.post(
        Uri.parse('$serverUrl/api/groups/leave'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $myToken',
        },
        body: jsonEncode({'groupId': currentChatId}),
      ).timeout(const Duration(seconds: 15));
      setState(() {
        currentChatId = '';
        currentChatName = '';
        currentChatType = 'PRIVATE';
        messages.clear();
      });
      // 刷新联系人列表
      _loadConversations();
    } catch (e) {
      print('退出群组失败: $e');
    }
  }

  Future<void> _destroyGroup() async {
    try {
      await http.delete(
        Uri.parse('$serverUrl/api/groups/$currentChatId'),
        headers: {'Authorization': 'Bearer $myToken'},
      ).timeout(const Duration(seconds: 15));
      setState(() {
        currentChatId = '';
        currentChatName = '';
        currentChatType = 'PRIVATE';
        messages.clear();
      });
      // 刷新联系人列表
      _loadConversations();
    } catch (e) {
      print('解散群组失败: $e');
    }
  }

  void _showDeviceManage() {
    showDialog(
      context: context,
      builder: (ctx) => DeviceManageDialog(
        serverUrl: serverUrl,
        token: myToken,
      ),
    );
  }

  void _showAdminPanel() {
    showDialog(
      context: context,
      builder: (ctx) => AdminPanelDialog(
        serverUrl: serverUrl,
        token: myToken,
        currentUserId: myUserId,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wsClosing = true;
    _socketSubscription?.cancel();
    for (final timer in _pendingTimers) {
      timer.cancel();
    }
    _pendingTimers.clear();
    socket?.sink.close();
    _wsClosing = false;
    if (!kIsWeb && !Platform.isAndroid) {
      _systemTray.destroy();
    }
    super.dispose();
  }
}

class _MoMoTalkSearchDelegate extends SearchDelegate<String> {
  final String serverUrl;
  final String token;
  final void Function(String uid, String name) onUserSelected;

  _MoMoTalkSearchDelegate({
    required this.serverUrl,
    required this.token,
    required this.onUserSelected,
  });

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () => query = '',
      ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, ''),
    );
  }

  Future<List<Map<String, dynamic>>> _search(String type) async {
    if (query.trim().isEmpty) return [];
    try {
      final uri = Uri.parse('$serverUrl/api/search?type=$type&q=${Uri.encodeComponent(query.trim())}');
      final response = await http.get(uri, headers: {'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        if (data is List) return data.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('搜索失败: $e');
    }
    return [];
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults(context);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults(context);
  }

  Widget _buildSearchResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return Center(
        child: Text('输入关键词搜索用户、群组、消息', style: TextStyle(color: AppColors.subtitle(context))),
      );
    }

    return FutureBuilder(
      future: Future.wait<List<Map<String, dynamic>>>([
        _search('USER'),
        _search('GROUP'),
        _search('MESSAGE'),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allData = snapshot.data as List<List<Map<String, dynamic>>>;
        final users = allData[0];
        final groups = allData[1];
        final messages = allData[2];

        return ListView(
          children: [
            if (users.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('用户', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary(context))),
              ),
              ...users.map((u) => ListTile(
                leading: CircleAvatar(child: Text((u['name'] as String? ?? '?')[0])),
                title: Text(u['name'] ?? ''),
                subtitle: Text('ID: ${u['friendCode'] ?? u['id'] ?? ''}'),
                onTap: () {
                  close(context, '');
                  onUserSelected(u['id'] ?? '', u['name'] ?? '');
                },
              )),
            ],
            if (groups.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('群组', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary(context))),
              ),
              ...groups.map((g) => ListTile(
                leading: const CircleAvatar(child: Text('👥')),
                title: Text(g['name'] ?? ''),
                subtitle: Text('码: ${g['groupCode'] ?? '?'}'),
              )),
            ],
            if (messages.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('消息', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary(context))),
              ),
              ...messages.map((m) {
                final sender = m['sender'] is Map ? m['sender'] as Map : {};
                final senderName = sender['name'] as String? ?? m['senderName'] as String? ?? '?';
                final convId = m['conversationId'] as String? ?? '';
                return ListTile(
                  leading: CircleAvatar(child: Text(senderName[0])),
                  title: Text(m['content'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('$senderName · ${m['createdAt'] ?? ''}'),
                  onTap: () {
                    close(context, '');
                    if (convId.isNotEmpty) {
                      onUserSelected(convId, senderName);
                    }
                  },
                );
              }),
            ],
            if (users.isEmpty && groups.isEmpty && messages.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text('未找到结果', style: TextStyle(color: AppColors.subtitle(context))),
              ),
          ],
        );
      },
    );
  }
}