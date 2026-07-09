import 'package:flutter/material.dart';
import '../models/post.dart';
import '../services/timeline_service.dart';
import '../theme/app_colors.dart';
import '../widgets/frulink_header.dart';
import '../widgets/channel_switcher.dart';
import '../widgets/post_card.dart';
import '../widgets/post_editor.dart';
import '../widgets/comment_section.dart';
import '../widgets/empty_state.dart';
import '../widgets/user_profile_page.dart';

/// Timeline 社交页面
/// 展示用户和好友的帖子，支持发帖、点赞、评论
/// 
/// 功能：
/// - 频道切换（公共/好友/关注/用户/群组）
/// - 帖子列表（支持分页加载）
/// - 发布新帖子
/// - 点赞/评论互动
/// - 查看用户资料
/// 
/// 布局：
/// - 顶部：FrulinkHeader（FruLink 风格标题栏）
/// - 中部：频道切换器 + 帖子列表
/// - 底部：发帖按钮（FAB）
class TimelinePage extends StatefulWidget {
  final TimelineService service;
  final String currentUserId;
  final String serverUrl;
  final ValueNotifier<int>? refreshNotifier;
  final ValueNotifier<int>? commentRefreshNotifier;
  final ValueNotifier<String>? lastCommentPostId;

  const TimelinePage({
    super.key,
    required this.service,
    required this.currentUserId,
    required this.serverUrl,
    this.refreshNotifier,
    this.commentRefreshNotifier,
    this.lastCommentPostId,
  });

  @override
  State<TimelinePage> createState() => TimelinePageState();
}

class TimelinePageState extends State<TimelinePage> {
  List<Post> _posts = [];
  List<Map<String, dynamic>> _following = [];
  String _currentChannel = '';
  bool _loading = false;
  String? _expandedPostId;

  String? get expandedPostId => _expandedPostId;

  @override
  void initState() {
    super.initState();
    _loadData();
    widget.refreshNotifier?.addListener(_onRefresh);
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onRefresh);
    super.dispose();
  }

  void _onRefresh() {
    _loadPosts().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _loading = true);
    _following = await widget.service.getFollowing();
    if (!mounted) return;
    await _loadPosts();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadPosts() async {
    _posts = await widget.service.getTimeline(channel: _currentChannel);
  }

  Future<void> refreshPosts() async {
    await _loadPosts();
    if (mounted) setState(() {});
  }

  Future<void> refreshIfExpanded(String postId) async {
    if (_expandedPostId == postId) {
      await refreshPosts();
    }
  }

  Future<void> _toggleLike(String postId) async {
    await widget.service.toggleLike(postId);
    if (!mounted) return;
    await _loadPosts();
    if (mounted) setState(() {});
  }

  Future<void> _deletePost(String postId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除帖子'),
        content: const Text('确定要删除这条帖子吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.service.deletePost(postId);
      if (!mounted) return;
      await _loadPosts();
      if (mounted) setState(() {});
    }
  }

  void _openEditor() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PostEditor(
          onPost: (content, channel, images, video) async {
            await widget.service.createPost(
              content: content,
              channel: channel,
              images: images,
              video: video,
            );
            await _loadPosts();
            if (mounted) setState(() {});
          },
          uploadFile: widget.service.uploadFile,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      body: Column(
        children: [
          // Header
          FrulinkHeader(
            title: _currentChannel == 'PUBLIC' ? '公共频道' : '频道',
            description: '所有人的帖子都在这里',
          ),

          // Channel switcher
          ChannelSwitcher(
            currentChannel: _currentChannel,
            channels: _following,
            onChannelChanged: (channel) {
              setState(() {
                _currentChannel = channel;
                _loading = true;
              });
              _loadPosts().then((_) => setState(() => _loading = false));
            },
          ),

          // Posts list
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _posts.isEmpty
                    ? EmptyState(onCreatePost: _openEditor)
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: ListView.builder(
                          padding: const EdgeInsets.only(bottom: 80),
                          itemCount: _posts.length,
                          itemBuilder: (context, index) {
                            final post = _posts[index];
                            return Column(
                              children: [
                                PostCard(
                                  post: post,
                                  serverUrl: widget.serverUrl,
                                  currentUserId: widget.currentUserId,
                                  onLike: (_) => _toggleLike(post.id),
                                  onDelete: _deletePost,
                                  onRepost: (_) async {
                                    await widget.service.repost(post.id);
                                    await _loadPosts();
                                    if (mounted) setState(() {});
                                  },
                                  onUserTap: (userId) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => UserProfilePage(
                                          userId: userId,
                                          serverUrl: widget.serverUrl,
                                          service: widget.service,
                                          currentUserId: widget.currentUserId,
                                          token: widget.service.token,
                                        ),
                                      ),
                                    );
                                  },
                                  onComment: (id) {
                                    setState(() {
                                      _expandedPostId = _expandedPostId == id ? null : id;
                                    });
                                  },
                                ),
                                if (_expandedPostId == post.id)
                                  CommentSection(
                                    postId: post.id,
                                    service: widget.service,
                                    commentRefreshNotifier: widget.commentRefreshNotifier,
                                    lastCommentPostId: widget.lastCommentPostId,
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openEditor,
        backgroundColor: AppColors.primary(context),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }
}
