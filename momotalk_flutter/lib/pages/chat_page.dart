import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../models/ui_message.dart';
import '../services/file_cache.dart';
import '../utils/download.dart' show saveFile;
import '../widgets/message_search_delegate.dart';
import '../widgets/user_card.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

class ChatPage extends StatefulWidget {
  final String chatName;
  final List<UiMessage> modelData;
  final String chatType;
  final String chatId;
  final Function(String)? onSendMessage;
  final VoidCallback? onOpenGroupManage;
  final Function()? onTyping;
  final String typingUserName;
  final bool isMobile;
  final String serverUrl;
  final String token;
  final void Function(String text)? onForward;
  final ValueNotifier<int>? refreshNotifier;
  final VoidCallback? onLoadMore;
  final bool hasMore;
  final bool isLoadingHistory;
  final String currentUserId;
  final void Function(String userId, String userName)? onOpenPrivateChat;

  const ChatPage({
    super.key,
    required this.chatName,
    required this.modelData,
    this.chatType = "PRIVATE",
    this.chatId = "",
    this.onSendMessage,
    this.onOpenGroupManage,
    this.onTyping,
    this.typingUserName = '',
    this.isMobile = false,
    this.serverUrl = '',
    this.token = '',
    this.onForward,
    this.refreshNotifier,
    this.onLoadMore,
    this.hasMore = true,
    this.isLoadingHistory = false,
    this.currentUserId = '',
    this.onOpenPrivateChat,
  });

  @override
  State<ChatPage> createState() => ChatPageState();
}

class ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final _picker = ImagePicker();
  final List<String> _pendingImages = [];
  final List<PlatformFile> _pendingFiles = [];
  String _pendingVideo = '';
  Timer? _typingTimer;
  bool _showScrollDown = false;

  // @mention
  List<Map<String, dynamic>> _allMembers = [];
  List<Map<String, dynamic>> _filteredMembers = [];
  bool _showMentionPopup = false;
  int _mentionCursorPos = 0;

  bool get _isNearBottom {
    if (!_scrollController.hasClients) return true;
    final pos = _scrollController.position;
    return pos.maxScrollExtent - pos.pixels < 150;
  }

  @override
  void initState() {
    super.initState();
    widget.refreshNotifier?.addListener(_onMessagesChanged);
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryScrollToBottom());
  }

  void _tryScrollToBottom() {
    if (!mounted) return;
    if (_scrollController.hasClients) {
      _scrollToBottom();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryScrollToBottom());
    }
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onMessagesChanged);
    _scrollController.removeListener(_onScroll);
    _typingTimer?.cancel();
    _messageController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool _scrollAtTop = false;

  void _onScroll() {
    final show = !_isNearBottom;
    if (show != _showScrollDown) {
      setState(() => _showScrollDown = show);
    }
    final atTop = _scrollController.hasClients && _scrollController.offset <= 0;
    if (atTop && !_scrollAtTop && widget.hasMore && !widget.isLoadingHistory) {
      _scrollAtTop = true;
      widget.onLoadMore?.call();
    } else if (!atTop) {
      _scrollAtTop = false;
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  // 公开滚动到底部的方法
  void scrollToBottom() {
    _scrollToBottom();
  }

  Future<void> _loadGroupMembers() async {
    try {
      final response = await http.get(
        Uri.parse('${widget.serverUrl}/api/groups/${widget.chatId}/members'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data =
            resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        _allMembers = List<Map<String, dynamic>>.from(data);
      }
    } catch (_) {}
  }

  void _onTextChanged(String text) {
    _typingTimer?.cancel();
    if (text.isNotEmpty) {
      widget.onTyping?.call();
      _typingTimer = Timer(const Duration(seconds: 3), () {});
    }

    if (widget.chatType == 'GROUP') {
      final cursorPos = _messageController.selection.baseOffset;
      final beforeCursor = cursorPos >= 0 ? text.substring(0, cursorPos) : '';
      final atIndex = beforeCursor.lastIndexOf('@');
      if (atIndex >= 0 && (atIndex == 0 || beforeCursor[atIndex - 1] == ' ')) {
        final query = beforeCursor.substring(atIndex + 1);
        if (!query.contains(' ')) {
          if (_allMembers.isEmpty) _loadGroupMembers();
          setState(() {
            _mentionCursorPos = atIndex;
            _showMentionPopup = true;
            _filteredMembers = _allMembers
                .where((m) => (m['userName'] as String)
                    .toLowerCase()
                    .startsWith(query.toLowerCase()))
                .toList();
          });
          return;
        }
      }
      setState(() => _showMentionPopup = false);
    }
  }

  Future<http.Response?> _apiRequest(String method, String path,
      {Map<String, dynamic>? body}) async {
    try {
      final uri = Uri.parse('${widget.serverUrl}$path');
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${widget.token}'
      };
      http.Response response;
      if (method == 'POST') {
        response = await http.post(uri,
            headers: headers, body: body != null ? jsonEncode(body) : null);
      } else if (method == 'DELETE') {
        response = await http.delete(uri, headers: headers);
      } else {
        response = await http.get(uri, headers: headers);
      }
      return response;
    } catch (e) {
      return null;
    }
  }

  void _openSearch() {
    showSearch<String?>(
      context: context,
      delegate: MessageSearchDelegate(
        serverUrl: widget.serverUrl,
        token: widget.token,
        conversationId: widget.chatId,
      ),
    );
  }

  Future<void> _saveFile(UiMessage message) async {
    final url = message.files.isNotEmpty ? message.files.first : '';
    final name = message.names.isNotEmpty ? message.names.first : 'download';
    if (url.isEmpty) return;
    final fullUrl = url.startsWith('http')
        ? url
        : '${widget.serverUrl}$url';
    try {
      final resp = await http.get(Uri.parse(fullUrl));
      if (resp.statusCode == 200) {
        final path = await saveFile(resp.bodyBytes, name);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已保存: $path')),
          );
        }
      }
    } catch (e) {
      debugPrint('[Chat] save error: $e');
    }
  }

  void _showMessagePopup(BuildContext ctx, UiMessage message, Offset position) {
    final items = <PopupMenuEntry<String>>[
      const PopupMenuItem(value: 'reply', child: ListTile(leading: Icon(Icons.reply), title: Text('回复'), dense: true)),
      if (message.body.isNotEmpty && message.files.isEmpty)
        const PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.copy), title: Text('复制'), dense: true)),
      if (message.files.isNotEmpty)
        const PopupMenuItem(value: 'save', child: ListTile(leading: Icon(Icons.save_alt), title: Text('保存'), dense: true)),
      const PopupMenuItem(value: 'forward', child: ListTile(leading: Icon(Icons.forward), title: Text('转发'), dense: true)),
      if (message.isMe && message.msgId.isNotEmpty)
        const PopupMenuItem(value: 'revoke', child: ListTile(leading: Icon(Icons.undo), title: Text('撤回'), dense: true)),
      if (message.isMe && message.msgId.isNotEmpty)
        const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit), title: Text('编辑'), dense: true)),
      if (message.msgId.isNotEmpty)
        const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete, color: Colors.red), title: Text('删除', style: TextStyle(color: Colors.red)), dense: true)),
    ];
    showMenu<String>(context: ctx, position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx + 1, position.dy + 1), items: items)
        .then((value) {
      if (value == null) return;
      switch (value) {
        case 'reply': Future.microtask(() => _replyTo(message)); break;
        case 'copy': Clipboard.setData(ClipboardData(text: message.body)); break;
        case 'save': _saveFile(message); break;
        case 'forward': widget.onForward?.call(message.body); break;
        case 'revoke': _revokeMessage(message.msgId); break;
        case 'edit': Future.microtask(() => _editMessage(message)); break;
        case 'delete': _deleteMessage(message.msgId); break;
      }
    });
  }

  void _showMessageMenu(UiMessage message) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.body.isNotEmpty && message.files.isEmpty)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('复制'),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: message.body));
                },
              ),
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('回复'),
              onTap: () {
                Navigator.pop(ctx);
                Future.microtask(() => _replyTo(message));
              },
            ),
            if (message.files.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.save_alt),
                title: const Text('保存'),
                onTap: () {
                  Navigator.pop(ctx);
                  _saveFile(message);
                },
              ),
            ListTile(
              leading: const Icon(Icons.forward),
              title: const Text('转发'),
              onTap: () {
                Navigator.pop(ctx);
                widget.onForward?.call(message.body);
              },
            ),
            if (message.isMe && message.msgId.isNotEmpty) ...[
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('撤回'),
                onTap: () {
                  Navigator.pop(ctx);
                  _revokeMessage(message.msgId);
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('编辑'),
                onTap: () {
                  Navigator.pop(ctx);
                  Future.microtask(() => _editMessage(message));
                },
              ),
            ],
            if (message.msgId.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('删除', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteMessage(message.msgId);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _revokeMessage(String msgId) async {
    final resp = await _apiRequest('POST', '/api/messages/$msgId/revoke');
    if (resp != null && resp.statusCode == 200 && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('消息已撤回')));
    }
  }

  Future<void> _deleteMessage(String msgId) async {
    final resp = await _apiRequest('DELETE', '/api/messages/$msgId');
    if (resp != null && resp.statusCode == 200 && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('消息已删除')));
    }
  }

  String? _editingMsgId;
  UiMessage? _replyToMsg;

  void _replyTo(UiMessage message) {
    if (!mounted) return;
    setState(() => _replyToMsg = message);
    _focusNode.requestFocus();
  }

  void _cancelReply() {
    setState(() => _replyToMsg = null);
  }

  String _replyPreviewText(UiMessage msg) {
    if (msg.body.isNotEmpty) {
      try {
        final parsed = jsonDecode(msg.body);
        if (parsed is Map) {
          if (parsed['body'] is String && (parsed['body'] as String).isNotEmpty) {
            return parsed['body'];
          }
          if (parsed['names'] is List && (parsed['names'] as List).isNotEmpty) {
            return (parsed['names'] as List).first.toString();
          }
          if (parsed['files'] is List && (parsed['files'] as List).isNotEmpty) {
            return '[文件]';
          }
        }
      } catch (_) {}
      return msg.body;
    }
    if (msg.names.isNotEmpty) return msg.names.first;
    if (msg.files.isNotEmpty) return '[文件]';
    return '';
  }

  void _editMessage(UiMessage message) {
    if (!mounted) return;
    setState(() => _editingMsgId = message.msgId);
    _messageController.text = message.body;
    _focusNode.requestFocus();
  }

  void _cancelEditing() {
    if (!mounted) return;
    setState(() => _editingMsgId = null);
    _messageController.clear();
    _focusNode.unfocus();
  }

  void _showImagePreview(String url) {
    final fullUrl = url.startsWith('http') ? url : '${widget.serverUrl}$url';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: Container(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: NetworkImage(fullUrl),
                fit: BoxFit.cover,
                colorFilter: const ColorFilter.mode(
                  Colors.black38, BlendMode.darken,
                ),
              ),
            ),
            child: InteractiveViewer(
              child: Center(
                child: Image.network(
                  fullUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (ctx, child, progress) {
                    if (progress == null) return child;
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  },
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white, size: 64),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshNotifier != widget.refreshNotifier) {
      oldWidget.refreshNotifier?.removeListener(_onMessagesChanged);
      widget.refreshNotifier?.addListener(_onMessagesChanged);
    }
    // 当消息列表更新时，自动滚动到底部
    if (widget.modelData.length != oldWidget.modelData.length) {
      // 延迟滚动，确保列表完全渲染后再滚动
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) {
          _scrollToBottom();
        }
      });
    }
  }

  void _onMessagesChanged() {
    if (!mounted) return;
    setState(() {});
    _scheduleScrollToBottom();
  }

  void _scheduleScrollToBottom() {
    Future.delayed(const Duration(milliseconds: 50), () {
      if (!mounted) return;
      if (_scrollController.hasClients) {
        if (_isNearBottom) _scrollToBottom();
      } else {
        _scheduleScrollToBottom();
      }
    });
  }

  void _handleSend() async {
    final text = _messageController.text.trim();
    if (text.isEmpty &&
        _pendingImages.isEmpty &&
        _pendingVideo.isEmpty &&
        _pendingFiles.isEmpty) {
      return;
    }

    // 编辑模式：发送编辑请求
    if (_editingMsgId != null) {
      final resp = await _apiRequest(
          'POST', '/api/messages/$_editingMsgId/edit',
          body: {'content': text});
      if (resp != null && resp.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('消息已编辑')));
        }
      }
      setState(() => _editingMsgId = null);
      _messageController.clear();
      return;
    }

    final uploadedUrls = <String>[];
    final uploadedMimes = <String>[];
    final uploadedNames = <String>[];

    Future<void> doUpload(dynamic source) async {
      try {
        var request = http.MultipartRequest(
            'POST', Uri.parse('${widget.serverUrl}/api/upload'));
        request.headers['Authorization'] = 'Bearer ${widget.token}';
        String name;
        if (kIsWeb) {
          if (source is PlatformFile) {
            name = source.name;
            request.files.add(http.MultipartFile.fromBytes('file', source.bytes!, filename: name));
          } else if (source is XFile) {
            final resp = await http.get(Uri.parse(source.path));
            name = source.path.split('/').last;
            request.files.add(http.MultipartFile.fromBytes('file', resp.bodyBytes, filename: name));
          } else {
            final resp = await http.get(Uri.parse(source as String));
            name = source.split('/').last;
            request.files.add(http.MultipartFile.fromBytes('file', resp.bodyBytes, filename: name));
          }
        } else {
          if (source is PlatformFile) {
            name = source.name;
            request.files.add(await http.MultipartFile.fromPath('file', source.path!));
          } else {
            name = (source as String).split('/').last;
            request.files.add(await http.MultipartFile.fromPath('file', source));
          }
        }
        final response = await request.send();
        if (response.statusCode == 200) {
          final body = jsonDecode(await response.stream.bytesToString());
          final data = (body is Map && body['success'] == true) ? body['data'] : body;
          if (data != null && data['url'] != null) {
            uploadedUrls.add(data['url']);
            uploadedMimes.add(data['mime'] ?? '');
            uploadedNames.add(data['name'] ?? name);
          }
        }
      } catch (e) {
        debugPrint('[Chat] upload error: $e');
      }
    }

    for (final path in _pendingImages) {
      await doUpload(path);
    }
    if (_pendingVideo.isNotEmpty) await doUpload(_pendingVideo);
    for (final file in _pendingFiles) {
      await doUpload(file);
    }

    // Build message content
    String content = text;
    if (uploadedUrls.isNotEmpty || _replyToMsg != null) {
      final msg = {
        'body': text,
        'files': uploadedUrls,
        'mimes': uploadedMimes,
        'names': uploadedNames,
        'images': uploadedUrls
            .where((u) => !u.contains('.mp4') && !u.contains('.mov'))
            .toList(),
        'video': uploadedUrls
                .where((u) => u.contains('.mp4') || u.contains('.mov'))
                .firstOrNull ??
            '',
        'otherFiles': uploadedUrls
            .where((u) =>
                !u.contains('.mp4') &&
                !u.contains('.mov') &&
                !u.contains('.jpg') &&
                !u.contains('.png') &&
                !u.contains('.gif'))
            .toList(),
      };
      if (_replyToMsg != null) {
        msg['reply'] = {
          'messageId': _replyToMsg!.msgId,
          'preview': _replyToMsg!.body,
        };
      }
      content = jsonEncode(msg);
    } else if (_replyToMsg != null) {
      content = jsonEncode({
        'body': text,
        'reply': {
          'messageId': _replyToMsg!.msgId,
          'preview': _replyToMsg!.body,
        },
      });
    }

    if (content.isNotEmpty || uploadedUrls.isNotEmpty) {
      widget.onSendMessage?.call(content);
      _messageController.clear();
      setState(() {
        _pendingImages.clear();
        _pendingFiles.clear();
        _pendingVideo = '';
        _replyToMsg = null;
      });
      _focusNode.requestFocus();
    }
  }

  void _showAttachMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo, color: AppColors.primary(context)),
              title: const Text('图片'),
              onTap: () async {
                Navigator.pop(context);
                final images = await _picker.pickMultiImage(
                    maxWidth: 1080, imageQuality: 85);
                if (images.isNotEmpty) {
                  for (final img in images) {
                    _pendingImages.add(img.path);
                  }
                  setState(() {});
                }
              },
            ),
            ListTile(
              leading: Icon(Icons.videocam, color: AppColors.primary(context)),
              title: const Text('视频'),
              onTap: () async {
                Navigator.pop(context);
                final video = await _picker.pickVideo(
                    source: ImageSource.gallery,
                    maxDuration: const Duration(seconds: 60));
                if (video != null) {
                  _pendingVideo = video.path;
                  setState(() {});
                }
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.attach_file, color: AppColors.primary(context)),
              title: const Text('文件'),
              onTap: () async {
                Navigator.pop(context);
                final result = await FilePicker.platform.pickFiles();
                if (result != null && result.files.isNotEmpty) {
                  _pendingFiles.add(result.files.single);
                  setState(() {});
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary(context),
        title: Text(
          widget.chatName,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        leading: widget.isMobile
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            onPressed: _openSearch,
          ),
          if (widget.chatType == "GROUP")
            IconButton(
              icon: const Icon(Icons.settings, color: Colors.white),
              onPressed: widget.onOpenGroupManage,
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            color: AppColors.divider(context).withOpacity(0.5),
            height: 1,
          ),
        ),
      ),
      body: Column(
        children: [
          // 加载更多指示器
          if (widget.isLoadingHistory)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          // 消息列表
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(15),
              itemCount: widget.modelData.length,
              itemBuilder: (context, index) {
                final message = widget.modelData[index];
                final isMe = message.isMe;
                final senderName = message.senderName.isEmpty
                    ? widget.chatName
                    : message.senderName;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    textDirection: isMe ? TextDirection.rtl : TextDirection.ltr,
                    children: [
                      // 头像 (仅显示对方头像)
                      if (!isMe)
                        GestureDetector(
                          onTap: message.senderId.isNotEmpty
                                ? () {
                                  final sid = message.senderId;
                                  final sname = message.senderName;
                                  showUserProfile(
                                    context: context,
                                    userId: sid,
                                    serverUrl: widget.serverUrl,
                                    token: widget.token,
                                    currentUserId: widget.currentUserId,
                                    groupId: widget.chatType == 'GROUP' ? widget.chatId : null,
                                    onSendMessage: (uid) => widget.onOpenPrivateChat?.call(uid, sname),
                                  );
                                }
                              : null,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppColors.onSurfaceVariant(context),
                                  shape: BoxShape.circle,
                                  image: message.senderAvatar.isNotEmpty
                                      ? DecorationImage(
                                          image: message.senderAvatar.startsWith('http')
                                              ? NetworkImage(message.senderAvatar)
                                              : NetworkImage('${widget.serverUrl}${message.senderAvatar}'),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child: message.senderAvatar.isEmpty
                                    ? Center(
                                        child: Text(
                                          senderName.isNotEmpty ? senderName[0] : "?",
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      )
                                    : null,
                              ),
                              if (widget.chatType == 'GROUP')
                                SizedBox(
                                  width: 40,
                                  child: Text(
                                    senderName,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: AppColors.subtitle(context),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(width: 10),

                      // 消息气泡
                      GestureDetector(
                        onSecondaryTapUp: (details) => _showMessagePopup(context, message, details.globalPosition),
                        onLongPress: () => _showMessageMenu(message),
                        child: Column(
                          crossAxisAlignment: isMe
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            // 回复引用显示
                            if (message.hasReply)
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width * 0.7,
                                ),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? Colors.white.withOpacity(0.2)
                                      : AppColors.divider(context),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isMe
                                        ? Colors.white.withOpacity(0.3)
                                        : AppColors.divider(context),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.reply,
                                      size: 12,
                                      color: isMe
                                          ? Colors.white70
                                          : Colors.grey[600],
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        message.replyPreview,
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.white70
                                              : Colors.grey[600],
                                          fontSize: 12,
                                          fontStyle: FontStyle.italic,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                            // 消息气泡主体
                            Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width * 0.7,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isMe
                                    ? AppColors.accent(context)
                                    : AppColors.surface(context),
                                borderRadius: BorderRadius.circular(12),
                                border: isMe
                                    ? null
                                    : Border.all(
                                        color: AppColors.divider(context),
                                        width: 1,
                                      ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 消息正文
                                  if (message.type == 'system')
                                    Text(
                                      message.body,
                                      style: TextStyle(
                                        color: AppColors.subtitle(context),
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                      textAlign: TextAlign.center,
                                    )
                                  else if (message.isFileMessage) ...[
                                    ...message.files
                                        .asMap()
                                        .entries
                                        .map((entry) {
                                      final url = entry.value;
                                      final mime =
                                          entry.key < message.mimes.length
                                              ? message.mimes[entry.key]
                                              : '';
                                      final isImage =
                                          mime.startsWith('image/') ||
                                              url.endsWith('.jpg') ||
                                              url.endsWith('.png') ||
                                              url.endsWith('.gif') ||
                                              url.endsWith('.webp');
                                      final displayUrl = url.startsWith('http')
                                          ? url
                                          : '${widget.serverUrl}$url';
                                      if (isImage) {
                                        return GestureDetector(
                                          onTap: () =>
                                              _showImagePreview(displayUrl),
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 4),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: _CachedImage(
                                                url: displayUrl,
                                                serverUrl: widget.serverUrl,
                                                width: 200,
                                                height: 200,
                  fit: BoxFit.contain,
                                                errorWidget: const Icon(Icons.broken_image, size: 40),
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                      return Container(
                                        padding: const EdgeInsets.all(8),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.insert_drive_file,
                                                size: 20),
                                            const SizedBox(width: 6),
                                            Flexible(
                                                child: Text(
                                                    entry.key < message.names.length
                                                        ? message.names[entry.key]
                                                        : url.split('/').last,
                                                    overflow:
                                                        TextOverflow.ellipsis)),
                                          ],
                                        ),
                                      );
                                    }),
                                    if (message.body.isNotEmpty)
                                      Text(
                                        message.body,
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.white
                                              : AppColors.onSurface(context),
                                          fontSize: 14,
                                          height: 1.2,
                                        ),
                                      ),
                                  ] else ...[
                                    Text(
                                      message.body,
                                      style: TextStyle(
                                        color: isMe
                                            ? Colors.white
                                            : AppColors.onSurface(context),
                                        fontSize: 14,
                                        height: 1.2,
                                      ),
                                    ),
                                    if (message.edited)
                                      Text(
                                        ' (已编辑)',
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.white60
                                              : AppColors.subtitle(context),
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                  ],
                                  // 提及用户显示
                                  if (message.hasMentions)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: message.mentionedUserNames
                                            .map(
                                              (name) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: isMe
                                                      ? Colors.white
                                                          .withOpacity(0.2)
                                                      : AppColors
                                                          .surfaceVariant(
                                                              context),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  '@$name',
                                                  style: TextStyle(
                                                    color: isMe
                                                        ? Colors.white
                                                        : AppColors.accent(
                                                            context),
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ),
                                  // 时间 + 已读回执
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          message.time.length >= 16
                                              ? message.time.substring(11, 16)
                                              : message.time,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: isMe
                                                ? Colors.white60
                                                : AppColors.subtitle(context),
                                          ),
                                        ),
                                        if (isMe && message.read)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(left: 4),
                                            child: Icon(Icons.done_all,
                                                size: 14,
                                                color: isMe
                                                    ? Colors.white70
                                                    : AppColors.primary(
                                                        context)),
                                          ),
                                        if (message.sending)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(left: 4),
                                            child: SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: isMe
                                                      ? Colors.white60
                                                      : AppColors.subtitle(
                                                          context)),
                                            ),
                                          ),
                                        if (message.failed)
                                          Icon(Icons.error,
                                              size: 14,
                                              color: AppColors.error(context)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // 待发送媒体预览
          if (_pendingImages.isNotEmpty ||
              _pendingVideo.isNotEmpty ||
              _pendingFiles.isNotEmpty)
            Container(
              height: 60,
              color: AppColors.surfaceVariant(context),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                children: [
                  ..._pendingImages.asMap().entries.map((entry) => Stack(
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: AppColors.surface(context),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: kIsWeb
                                  ? Image.network(
                                      entry.value,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(Icons.image,
                                          color: AppColors.subtitle(context)),
                                    )
                                  : Image.file(
                                      File(entry.value),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(Icons.image,
                                          color: AppColors.subtitle(context)),
                                    ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 5,
                            child: GestureDetector(
                              onTap: () => setState(
                                  () => _pendingImages.removeAt(entry.key)),
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                    color: AppColors.error(context),
                                    shape: BoxShape.circle),
                                child: const Icon(Icons.close,
                                    size: 10, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      )),
                  if (_pendingVideo.isNotEmpty)
                    Stack(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: AppColors.surface(context)),
                          child: Icon(Icons.videocam,
                              color: AppColors.primary(context)),
                        ),
                        Positioned(
                          top: 0,
                          right: 5,
                          child: GestureDetector(
                            onTap: () => setState(() => _pendingVideo = ''),
                            child: Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                  color: AppColors.error(context),
                                  shape: BoxShape.circle),
                              child: const Icon(Icons.close,
                                  size: 10, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ..._pendingFiles.asMap().entries.map((entry) => Stack(
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: AppColors.surface(context)),
                            child: Icon(Icons.insert_drive_file,
                                color: AppColors.primary(context)),
                          ),
                          Positioned(
                            top: 0,
                            right: 5,
                            child: GestureDetector(
                              onTap: () => setState(
                                  () => _pendingFiles.removeAt(entry.key)),
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                    color: AppColors.error(context),
                                    shape: BoxShape.circle),
                                child: const Icon(Icons.close,
                                    size: 10, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      )),
                ],
              ),
            ),

          // 输入栏
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 编辑指示
              if (_editingMsgId != null)
                Container(
                  color: AppColors.primary(context).withOpacity(0.1),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
                  child: Row(
                    children: [
                      Icon(Icons.edit,
                          size: 16, color: AppColors.primary(context)),
                      const SizedBox(width: 8),
                      Text('编辑消息',
                          style: TextStyle(
                              color: AppColors.primary(context), fontSize: 12)),
                      const Spacer(),
                      GestureDetector(
                        onTap: _cancelEditing,
                        child: Icon(Icons.close,
                            size: 16, color: AppColors.subtitle(context)),
                      ),
                    ],
                  ),
                ),
              if (widget.typingUserName.isNotEmpty)
                Container(
                  color: AppColors.surface(context),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.subtitle(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${widget.typingUserName} 正在输入...',
                        style: TextStyle(
                          color: AppColors.subtitle(context),
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_replyToMsg != null)
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                  color: AppColors.surface(context),
                  child: Row(
                    children: [
                      Icon(Icons.reply, size: 16, color: AppColors.primary(context)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _replyPreviewText(_replyToMsg!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: AppColors.subtitle(context)),
                        ),
                      ),
                      GestureDetector(
                        onTap: _cancelReply,
                        child: Icon(Icons.close, size: 16, color: AppColors.subtitle(context)),
                      ),
                    ],
                  ),
                ),
              Stack(
                children: [
                  if (_showMentionPopup && _filteredMembers.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 60),
                      constraints: const BoxConstraints(maxHeight: 160),
                      decoration: BoxDecoration(
                        color: AppColors.surface(context),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 6)
                        ],
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _filteredMembers.length,
                        itemBuilder: (ctx, i) {
                          final m = _filteredMembers[i];
                          final name = (m['userName'] as String?) ?? '';
                          return ListTile(
                            dense: true,
                            title:
                                Text('@$name', style: const TextStyle(fontSize: 13)),
                            onTap: () {
                              final text = _messageController.text;
                              final before =
                                  text.substring(0, _mentionCursorPos);
                              final after = text.substring(
                                  _messageController.selection.baseOffset);
                              _messageController.text = '$before@$name $after';
                              _messageController.selection =
                                  TextSelection.collapsed(
                                      offset: before.length + name.length + 2);
                              setState(() => _showMentionPopup = false);
                            },
                          );
                        },
                      ),
                    ),
                  Container(
                    height: 60,
                    color: AppColors.surface(context),
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        // + 按钮
                        GestureDetector(
                          onTap: () => _showAttachMenu(context),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceVariant(context),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.add,
                                color: AppColors.primary(context), size: 20),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // 输入框
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            focusNode: _focusNode,
                            decoration: InputDecoration(
                              hintText: "输入消息...",
                              hintStyle:
                                  TextStyle(color: AppColors.subtitle(context)),
                              filled: true,
                              fillColor: AppColors.surfaceVariant(context),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: BorderSide(
                                  color: AppColors.primary(context),
                                  width: 1,
                                ),
                              ),
                            ),
                            style: TextStyle(
                              color: AppColors.onSurface(context),
                              fontSize: 14,
                            ),
                            onChanged: _onTextChanged,
                            onSubmitted: (_) => _handleSend(),
                          ),
                        ),

                        const SizedBox(width: 10),

                        // 发送按钮
                        Container(
                          height: 45,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppColors.primary(context),
                                AppColors.primaryDark(context),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    AppColors.primary(context).withOpacity(0.3),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: _handleSend,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              elevation: 0,
                            ),
                            child: const Text(
                              '发送',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _showScrollDown
          ? FloatingActionButton.small(
              onPressed: _scrollToBottom,
              child: const Icon(Icons.arrow_downward),
            )
          : null,
    );
  }
}

class _CachedImage extends StatefulWidget {
  final String url;
  final String? serverUrl;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Widget errorWidget;

  const _CachedImage({
    required this.url,
    this.serverUrl,
    this.width,
    this.height,
    this.fit,
    this.errorWidget = const Icon(Icons.broken_image, size: 40),
  });

  @override
  State<_CachedImage> createState() => _CachedImageState();
}

class _CachedImageState extends State<_CachedImage> {
  File? _cachedFile;
  bool _loading = true;
  late final String _fullUrl;

  @override
  void initState() {
    super.initState();
    _fullUrl = widget.url.startsWith('http')
        ? widget.url
        : '${widget.serverUrl ?? ''}${widget.url}';
    if (kIsWeb) {
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final cache = await FileCache.getInstance();
    if (cache.isCached(_fullUrl)) {
      if (mounted) {
        setState(() {
        _cachedFile = cache.getCached(_fullUrl);
        _loading = false;
      });
      }
    } else {
      try {
        final path = await cache.download(_fullUrl);
        if (mounted) {
          setState(() {
          _cachedFile = File(path);
          _loading = false;
        });
        }
      } catch (_) {
        if (mounted) setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        width: widget.width ?? 200,
        height: widget.height ?? 200,
        color: Colors.grey[200],
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (kIsWeb) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          _fullUrl,
          width: widget.width,
          height: widget.height,
          fit: widget.fit ?? BoxFit.cover,
          errorBuilder: (_, __, ___) => widget.errorWidget,
        ),
      );
    }
    if (_cachedFile != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          _cachedFile!,
          width: widget.width,
          height: widget.height,
          fit: widget.fit ?? BoxFit.cover,
          errorBuilder: (_, __, ___) => widget.errorWidget,
        ),
      );
    }
    return widget.errorWidget;
  }
}
