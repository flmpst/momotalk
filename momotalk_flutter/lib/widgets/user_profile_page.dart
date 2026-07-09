import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/post.dart';
import '../services/timeline_service.dart';
import '../theme/app_colors.dart';
import 'post_card.dart';

class UserProfilePage extends StatefulWidget {
  final String userId;
  final String serverUrl;
  final TimelineService service;
  final String currentUserId;
  final String token;

  const UserProfilePage({
    super.key,
    required this.userId,
    required this.serverUrl,
    required this.service,
    required this.currentUserId,
    required this.token,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  Map<String, dynamic>? _userInfo;
  List<Post> _posts = [];
  bool _loading = true;
  bool _isFollowing = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);

    _posts = await widget.service.getUserPosts(widget.userId);
    final following = await widget.service.getFollowing();
    _isFollowing = following.any((f) => f['userId'] == widget.userId);

    try {
      final response = await http.get(
        Uri.parse('${widget.serverUrl}/api/users/${widget.userId}'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        _userInfo = data is Map<String, dynamic> ? data : null;
      }
    } catch (e) {
      debugPrint('获取用户信息失败: $e');
      if (_posts.isNotEmpty) {
        _userInfo = {
          'name': _posts.first.userName,
          'avatar': _posts.first.avatar,
          'bio': '',
          'role': 'user',
          'banned': false,
        };
      }
    }

    setState(() => _loading = false);
  }

  Future<void> _toggleFollow() async {
    if (_isFollowing) {
      await widget.service.unfollow(widget.userId);
    } else {
      await widget.service.follow(widget.userId);
    }
    setState(() => _isFollowing = !_isFollowing);
  }

  @override
  Widget build(BuildContext context) {
    final role = _userInfo?['role'] ?? 'user';
    final isBanned = _userInfo?['banned'] == true;
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      appBar: AppBar(
        backgroundColor: AppColors.primary(context),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _userInfo?['name'] ?? '用户',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _userInfo == null
              ? const Center(child: Text('用户不存在'))
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 40,
                              backgroundColor: AppColors.surfaceVariant(context),
                              child: Text(
                                (_userInfo!['name'] ?? '?')[0],
                                style: TextStyle(
                                  fontSize: 32,
                                  color: AppColors.onSurfaceVariant(context),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _userInfo!['name'] ?? '',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: AppColors.onBackground(context),
                              ),
                            ),
                            Text(
                              '@${(_userInfo!['name'] ?? '').toString().toLowerCase().replaceAll(' ', '_')}',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.subtitle(context),
                              ),
                            ),
                            if (role == 'admin')
                              Container(
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade700,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text('管理员',
                                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                            if (isBanned)
                              Container(
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade700,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text('已封禁',
                                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                            if (_userInfo!['bio'] != null && (_userInfo!['bio'] as String).isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  _userInfo!['bio'],
                                  style: TextStyle(color: AppColors.subtitle(context)),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            const SizedBox(height: 16),
                            if (widget.userId != widget.currentUserId)
                              ElevatedButton(
                                onPressed: _toggleFollow,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isFollowing
                                      ? AppColors.surfaceVariant(context)
                                      : AppColors.primary(context),
                                  foregroundColor: _isFollowing
                                      ? AppColors.onBackground(context)
                                      : Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                child: Text(_isFollowing ? '已关注' : '关注'),
                              ),
                          ],
                        ),
                      ),
                      Divider(color: AppColors.divider(context)),
                      if (_posts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            '暂无帖子',
                            style: TextStyle(color: AppColors.subtitle(context)),
                          ),
                        )
                      else
                        ..._posts.map((post) => PostCard(
                          post: post,
                          serverUrl: widget.serverUrl,
                          currentUserId: widget.currentUserId,
                          onRepost: (_) async {
                            await widget.service.repost(post.id);
                            await _loadData();
                          },
                        )),
                    ],
                  ),
                ),
    );
  }
}
