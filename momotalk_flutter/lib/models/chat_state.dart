import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../services/database_service.dart';

/// 聊天应用的状态管理类
/// 使用 ChangeNotifier 实现状态管理，可以被 Provider 监听
/// 
/// 管理的状态：
/// - 用户信息（ID、名称、token、头像等）
/// - 当前聊天信息（聊天ID、名称、类型）
/// - 联系人列表
/// - 消息列表
/// - WebSocket 连接
/// - 页面状态（当前页面、是否显示服务器选择等）
/// 
/// 使用方式：
/// ```dart
/// final chatState = Provider.of<ChatState>(context);
/// chatState.myUserId = 'new_user_id'; // 自动通知监听者
/// ```
class ChatState extends ChangeNotifier {
  // 数据库服务
  final MessageDatabaseService _dbService = MessageDatabaseService();
  
  // 用户信息
  String _serverUrl = "http://127.0.0.1:3000";
  String _socketUrl = "ws://127.0.0.1:3000/ws";
  String _myUserId = "";
  String _myUserName = "";
  String _myFriendCode = "";
  String _myToken = "";
  String _myAvatar = "";
  String _myBio = "";
  
  // 当前聊天信息
  String _currentChatId = "";
  String _currentChatName = "";
  String _currentChatType = "PRIVATE";
  
  // 数据模型
  final List<Map<String, dynamic>> _contacts = [];
  final List<Map<String, dynamic>> _messages = [];
  
  // WebSocket连接
  WebSocketChannel? _socket;
  
  // 页面状态
  int _currentPage = 0;
  bool _showServerSelect = true;
  bool _darkMode = false;
  int _themeMode = 0; // 0=跟随系统, 1=浅色, 2=深色
  
  // Getters
  String get serverUrl => _serverUrl;
  String get socketUrl => _socketUrl;
  String get myUserId => _myUserId;
  String get myUserName => _myUserName;
  String get myFriendCode => _myFriendCode;
  String get myToken => _myToken;
  String get myAvatar => _myAvatar;
  String get myBio => _myBio;
  String get currentChatId => _currentChatId;
  String get currentChatName => _currentChatName;
  String get currentChatType => _currentChatType;
  List<Map<String, dynamic>> get contacts => List.unmodifiable(_contacts);
  List<Map<String, dynamic>> get messages => List.unmodifiable(_messages);
  int get currentPage => _currentPage;
  bool get darkMode => _darkMode;
  int get themeMode => _themeMode;
  bool get showServerSelect => _showServerSelect;
  WebSocketChannel? get socket => _socket;
  
  // 获取实际的 ThemeMode
  ThemeMode get resolvedThemeMode {
    switch (_themeMode) {
      case 1: return ThemeMode.light;
      case 2: return ThemeMode.dark;
      default: return ThemeMode.system;
    }
  }
  
  // Setters with notification
  set serverUrl(String value) {
    _serverUrl = value;
    notifyListeners();
  }
  
  set socketUrl(String value) {
    _socketUrl = value;
    notifyListeners();
  }
  
  set myUserId(String value) {
    _myUserId = value;
    notifyListeners();
  }
  
  set myUserName(String value) {
    _myUserName = value;
    notifyListeners();
  }
  
  set myFriendCode(String value) {
    _myFriendCode = value;
    notifyListeners();
  }
  
  set myToken(String value) {
    _myToken = value;
    notifyListeners();
  }
  
  set myAvatar(String value) {
    _myAvatar = value;
    notifyListeners();
  }
  
  set myBio(String value) {
    _myBio = value;
    notifyListeners();
  }
  
  set currentChatId(String value) {
    _currentChatId = value;
    notifyListeners();
  }
  
  set currentChatName(String value) {
    _currentChatName = value;
    notifyListeners();
  }
  
  set currentChatType(String value) {
    _currentChatType = value;
    notifyListeners();
  }
  
  set currentPage(int value) {
    _currentPage = value;
    notifyListeners();
  }
  
  set showServerSelect(bool value) {
    _showServerSelect = value;
    notifyListeners();
  }
  
  set darkMode(bool value) {
    _darkMode = value;
    notifyListeners();
  }
  
  set themeMode(int value) {
    _themeMode = value;
    _darkMode = (value == 2) || (value == 0 && WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);
    notifyListeners();
  }
  
  void cycleThemeMode() {
    _themeMode = (_themeMode + 1) % 3;
    if (_themeMode == 0) {
      _darkMode = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    } else {
      _darkMode = _themeMode == 2;
    }
    notifyListeners();
  }
  
  set socket(WebSocketChannel? value) {
    _socket = value;
    notifyListeners();
  }
  
  // 联系人操作方法
  void addContact(Map<String, dynamic> contact) {
    _contacts.add(contact);
    notifyListeners();
  }
  
  void clearContacts() {
    _contacts.clear();
    notifyListeners();
  }
  
  void updateContacts(List<Map<String, dynamic>> newContacts) {
    _contacts.clear();
    _contacts.addAll(newContacts);
    notifyListeners();
  }
  
  // 消息操作方法
  void addMessage(Map<String, dynamic> message) {
    _messages.add(message);
    
    // 保存消息到数据库
    _saveMessageToDatabase(message);
    
    notifyListeners();
  }
  
  // 保存消息到数据库
  Future<void> _saveMessageToDatabase(Map<String, dynamic> message) async {
    try {
      await _dbService.saveMessage({
        'senderId': message['senderId'] ?? '',
        'receiverId': message['receiverId'] ?? '',
        'chatType': currentChatType,
        'content': message['content'] ?? '',
        'senderName': message['senderName'] ?? '',
        'createdAt': message['time'] ?? DateTime.now().toIso8601String(),
      });
    } catch (e) {
      print('保存消息到数据库失败: $e');
    }
  }
  
  void clearMessages() {
    _messages.clear();
    notifyListeners();
  }
  
  void updateMessages(List<Map<String, dynamic>> newMessages) {
    _messages.clear();
    _messages.addAll(newMessages);
    notifyListeners();
  }
  
  // 从数据库加载消息
  Future<void> loadMessagesFromDatabase(String targetId, String chatType) async {
    try {
      final history = await _dbService.loadHistory(myUserId, targetId, chatType);
      updateMessages(history);
      
      // 同时保存到数据库
      for (final msg in history) {
        await _dbService.saveMessage({
          'senderId': msg['senderId'],
          'receiverId': targetId,
          'chatType': chatType,
          'content': msg['content'],
          'senderName': msg['senderName'],
          'createdAt': msg['time'],
        });
      }
    } catch (e) {
      print('从数据库加载消息失败: $e');
    }
  }
  
  void removeLastMessage() {
    if (_messages.isNotEmpty) {
      _messages.removeLast();
      notifyListeners();
    }
  }
  
  // 检查自动登录
  Future<void> checkAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');

    if (token != null && token.isNotEmpty) {
      await validateToken(token);
    }
  }
  
  // 验证token
  Future<void> validateToken(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$_serverUrl/api/auth/me'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        // 后端返回 {success: true, data: {id, name, ...}}
        final user = resp['success'] == true ? resp['data'] : resp;
        // 将token也传递给handleLoginDone，因为/api/auth/me接口可能不返回token
        handleLoginDone(user, _serverUrl, token: token);
      } else {
        myToken = "";
      }
    } catch (e) {
      print('验证token失败: $e');
    }
  }
  
  // 处理登录完成
  void handleLoginDone(Map<String, dynamic> user, String url, {String? token}) {
    // 如果没有传入token参数，尝试从user对象中获取（用于登录接口）
    myToken = token ?? user['token'] ?? '';
    myUserId = user['id'] ?? '';
    myUserName = user['name'] ?? '';
    myFriendCode = user['friendCode'] ?? '';
    myBio = user['bio'] ?? '';
    serverUrl = url;
    socketUrl = url.replaceFirst('http://', 'ws://').replaceFirst('https://', 'wss://') + '/ws';
    
    // 保存token到本地存储
    _saveTokenToStorage(myToken);
  }
  
  // 保存token到存储
  Future<void> _saveTokenToStorage(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', token);
      print('✅ Token已保存到本地存储');
    } catch (e) {
      print('❌ 保存token失败: $e');
    }
  }
  
  // 清除token
  Future<void> clearTokenFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('token');
      print('✅ Token已从本地存储清除');
    } catch (e) {
      print('❌ 清除token失败: $e');
    }
  }
  
  // 登出
  void logout() {
    myUserId = '';
    myUserName = '';
    myFriendCode = '';
    myToken = '';
    currentChatId = '';
    currentChatName = '';
    currentChatType = 'PRIVATE';
    showServerSelect = true;
    clearContacts();
    clearMessages();
    
    // 关闭WebSocket连接
    _socket?.sink.close();
    _socket = null;
    
    // 清除本地存储的token
    clearTokenFromStorage();
  }
  
  @override
  void dispose() {
    _socket?.sink.close();
    _dbService.close();
    super.dispose();
  }
}