import 'package:flutter/material.dart';
import '../models/post.dart';
import '../services/timeline_service.dart';
import '../theme/app_colors.dart';

class CommentSection extends StatefulWidget {
  final String postId;
  final TimelineService service;
  final ValueNotifier<int>? commentRefreshNotifier;
  final ValueNotifier<String>? lastCommentPostId;

  const CommentSection({
    super.key,
    required this.postId,
    required this.service,
    this.commentRefreshNotifier,
    this.lastCommentPostId,
  });

  @override
  State<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<CommentSection> {
  List<Comment> _comments = [];
  bool _loading = false;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadComments();
    widget.commentRefreshNotifier?.addListener(_onRefresh);
    widget.lastCommentPostId?.addListener(_onRefresh);
  }

  @override
  void dispose() {
    widget.commentRefreshNotifier?.removeListener(_onRefresh);
    widget.lastCommentPostId?.removeListener(_onRefresh);
    _controller.dispose();
    super.dispose();
  }

  void _onRefresh() {
    if (widget.lastCommentPostId?.value == widget.postId) {
      _loadComments();
    }
  }

  Future<void> _loadComments() async {
    if (!mounted) return;
    setState(() => _loading = true);
    _comments = await widget.service.getComments(widget.postId);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addComment() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final comment = await widget.service.addComment(widget.postId, text);
    if (comment != null && mounted) {
      setState(() => _comments.add(comment));
      _controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant(context),
        border: Border(
          top: BorderSide(color: AppColors.divider(context)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '评论 (${_comments.length})',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.onBackground(context),
            ),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_comments.isEmpty)
            Text(
              '暂无评论',
              style: TextStyle(color: AppColors.subtitle(context)),
            )
          else
            ..._comments.map((c) => _buildCommentItem(c)),
          const SizedBox(height: 8),
          // Input
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  decoration: InputDecoration(
                    hintText: '输入评论...',
                    hintStyle: TextStyle(color: AppColors.subtitle(context)),
                    filled: true,
                    fillColor: AppColors.surface(context),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  style: TextStyle(color: AppColors.onBackground(context)),
                  onSubmitted: (_) => _addComment(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(Icons.send, color: AppColors.primary(context)),
                onPressed: _addComment,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCommentItem(Comment comment) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: AppColors.surfaceVariant(context),
            child: Text(
              comment.userName.isNotEmpty ? comment.userName[0] : '?',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.onSurfaceVariant(context),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      comment.userName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.onBackground(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatTime(comment.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.subtitle(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  comment.content,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.onBackground(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(String createdAt) {
    try {
      final date = DateTime.parse(createdAt);
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 1) return '刚刚';
      if (diff.inHours < 1) return '${diff.inMinutes}分钟前';
      if (diff.inDays < 1) return '${diff.inHours}小时前';
      return '${date.month}/${date.day}';
    } catch (e) {
      return '';
    }
  }
}
