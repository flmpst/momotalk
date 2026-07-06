import 'package:flutter/material.dart';
import '../models/post.dart';
import '../services/timeline_service.dart';
import '../theme/app_colors.dart';
import 'post_card.dart';

class UserProfilePage extends StatefulWidget {
  final String userId;
  final String serverUrl;
  final TimelineService service;
  final String currentUserId;

  const UserProfilePage({
    super.key,
    required this.userId,
    required this.serverUrl,
    required this.service,
    required this.currentUserId,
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

    // Load user posts
    _posts = await widget.service.getTimeline(channel: widget.userId);

    // Check if following
    final following = await widget.service.getFollowing();
    _isFollowing = following.any((f) => f['userId'] == widget.userId);

    // Get user info from first post or default
    if (_posts.isNotEmpty) {
      _userInfo = {
        'name': _posts.first.userName,
        'avatar': _posts.first.avatar,
        'bio': '',
      };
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
                      // Profile header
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
                      // Posts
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
                        )),
                    ],
                  ),
                ),
    );
  }
}
