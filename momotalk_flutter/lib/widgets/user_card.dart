import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_colors.dart';
import 'user_profile_page.dart';
import '../services/timeline_service.dart';

Future<void> showUserProfile({
  required BuildContext context,
  required String userId,
  required String serverUrl,
  required String token,
  required String currentUserId,
  String? groupId,
  String? groupRole,
  void Function(String userId)? onSendMessage,
}) async {
  final isMobile = MediaQuery.of(context).size.width < 600;
  if (isMobile) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _UserCardPage(
          userId: userId,
          serverUrl: serverUrl,
          token: token,
          currentUserId: currentUserId,
          groupId: groupId,
          groupRole: groupRole,
          onSendMessage: onSendMessage,
        ),
      ),
    );
  } else {
    await showDialog(
      context: context,
      builder: (context) => _UserCardDialog(
        userId: userId,
        serverUrl: serverUrl,
        token: token,
        currentUserId: currentUserId,
        groupId: groupId,
        groupRole: groupRole,
        onSendMessage: onSendMessage,
      ),
    );
  }
}

class _UserCardBody extends StatefulWidget {
  final String userId;
  final String serverUrl;
  final String token;
  final String currentUserId;
  final String? groupId;
  final String? groupRole;
  final void Function(String userId)? onSendMessage;

  const _UserCardBody({
    required this.userId,
    required this.serverUrl,
    required this.token,
    required this.currentUserId,
    this.groupId,
    this.groupRole,
    this.onSendMessage,
  });

  @override
  State<_UserCardBody> createState() => _UserCardBodyState();
}

class _UserCardBodyState extends State<_UserCardBody> {
  Map<String, dynamic>? _user;
  bool _loading = true;
  bool _isFollowing = false;
  bool _isFriend = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final response = await http.get(
        Uri.parse('${widget.serverUrl}/api/users/${widget.userId}'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        if (data is Map<String, dynamic>) {
          _user = data;
          _isFollowing = data['isFollowing'] == true;
          _isFriend = data['isFriend'] == true;
        }
      }
    } catch (e) {
      debugPrint('UserCard: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggleFollow() async {
    final svc = TimelineService(serverUrl: widget.serverUrl, token: widget.token);
    final ok = _isFollowing
        ? await svc.unfollow(widget.userId)
        : await svc.follow(widget.userId);
    if (ok && mounted) setState(() => _isFollowing = !_isFollowing);
  }

  Future<void> _sendFriendRequest() async {
    final fc = _user?['friendCode'] as String?;
    if (fc == null || fc.isEmpty) return;
    try {
      final response = await http.post(
        Uri.parse('${widget.serverUrl}/api/friends/request'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode({'friendCode': fc}),
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('好友请求已发送')));
      } else {
        final resp = jsonDecode(response.body) as Map? ?? {};
        final err = resp['error'];
        final msg = err is Map ? err['message'] ?? '发送失败' : '发送失败';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('网络错误: $e')));
    }
  }

  bool get _isSelf => widget.userId == widget.currentUserId;

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_user == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('用户不存在')),
      );
    }

    final u = _user!;
    final name = u['name'] ?? '';
    final avatar = u['avatar'] ?? '';
    final bio = u['bio'] ?? '';
    final online = u['online'] == true;
    final role = u['role'] ?? 'user';
    final isAdmin = role == 'admin';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 24),
        CircleAvatar(
          radius: 40,
          backgroundColor: AppColors.surfaceVariant(context),
          backgroundImage: avatar.isNotEmpty
              ? (avatar.startsWith('http') ? NetworkImage(avatar) : NetworkImage('${widget.serverUrl}$avatar'))
              : null,
          child: avatar.isEmpty
              ? Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: AppColors.onSurfaceVariant(context),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.onBackground(context),
              ),
            ),
            if (online)
              Container(
                margin: const EdgeInsets.only(left: 8),
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFF52C41A),
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        if (bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              bio,
              style: TextStyle(color: AppColors.subtitle(context), fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            if (isAdmin)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('管理员',
                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            if (widget.groupRole != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(widget.groupRole!,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (!_isSelf)
          Wrap(
            spacing: 8,
            children: [
              if (_isFriend)
                SizedBox(
                  height: 36,
                  child: ElevatedButton.icon(
                    onPressed: () => widget.onSendMessage?.call(widget.userId),
                    icon: const Icon(Icons.message, size: 16),
                    label: const Text('发消息'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary(context),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 36,
                  child: ElevatedButton.icon(
                    onPressed: _sendFriendRequest,
                    icon: const Icon(Icons.person_add, size: 16),
                    label: const Text('加好友'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary(context),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    ),
                  ),
                ),
              SizedBox(
                height: 36,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => UserProfilePage(
                          userId: widget.userId,
                          serverUrl: widget.serverUrl,
                          service: TimelineService(serverUrl: widget.serverUrl, token: widget.token),
                          currentUserId: widget.currentUserId,
                          token: widget.token,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.person, size: 16),
                  label: const Text('查看主页'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.onBackground(context),
                    side: BorderSide(color: AppColors.border(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                ),
              ),
              SizedBox(
                height: 36,
                child: OutlinedButton.icon(
                  onPressed: _toggleFollow,
                  icon: Icon(_isFollowing ? Icons.favorite : Icons.favorite_border, size: 16),
                  label: Text(_isFollowing ? '已关注' : '关注'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _isFollowing ? AppColors.subtitle(context) : AppColors.primary(context),
                    side: BorderSide(color: _isFollowing ? AppColors.border(context) : AppColors.primary(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _UserCardDialog extends StatelessWidget {
  final String userId;
  final String serverUrl;
  final String token;
  final String currentUserId;
  final String? groupId;
  final String? groupRole;
  final void Function(String userId)? onSendMessage;

  const _UserCardDialog({
    required this.userId,
    required this.serverUrl,
    required this.token,
    required this.currentUserId,
    this.groupId,
    this.groupRole,
    this.onSendMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    const Spacer(),
                    IconButton(
                      icon: Icon(Icons.close, color: AppColors.onSurfaceVariant(context)),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              _UserCardBody(
                userId: userId,
                serverUrl: serverUrl,
                token: token,
                currentUserId: currentUserId,
                groupId: groupId,
                groupRole: groupRole,
                onSendMessage: onSendMessage,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserCardPage extends StatelessWidget {
  final String userId;
  final String serverUrl;
  final String token;
  final String currentUserId;
  final String? groupId;
  final String? groupRole;
  final void Function(String userId)? onSendMessage;

  const _UserCardPage({
    required this.userId,
    required this.serverUrl,
    required this.token,
    required this.currentUserId,
    this.groupId,
    this.groupRole,
    this.onSendMessage,
  });

  @override
  Widget build(BuildContext context) {
    final u = _UserCardBody(
      userId: userId,
      serverUrl: serverUrl,
      token: token,
      currentUserId: currentUserId,
      groupId: groupId,
      groupRole: groupRole,
      onSendMessage: onSendMessage,
    );
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary(context),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('用户卡片', style: TextStyle(color: Colors.white)),
      ),
      body: SingleChildScrollView(child: u),
    );
  }
}
