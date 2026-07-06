import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/post.dart';
import '../theme/app_colors.dart';
import 'post_media.dart';

class PostCard extends StatelessWidget {
  final Post post;
  final String serverUrl;
  final String currentUserId;
  final Function(String)? onLike;
  final Function(String)? onComment;
  final Function(String)? onDelete;
  final Function(String)? onUserTap;
  final Function(String)? onRepost;

  const PostCard({
    super.key,
    required this.post,
    required this.serverUrl,
    required this.currentUserId,
    this.onLike,
    this.onComment,
    this.onDelete,
    this.onUserTap,
    this.onRepost,
  });

  String _formatTime(String createdAt) {
    try {
      final date = DateTime.parse(createdAt);
      final now = DateTime.now();
      final diff = now.difference(date);
      if (diff.inMinutes < 1) return '刚刚';
      if (diff.inHours < 1) return '${diff.inMinutes}分钟前';
      if (diff.inDays < 1) return '${diff.inHours}小时前';
      if (diff.inDays < 7) return '${diff.inDays}天前';
      return '${date.month}/${date.day}';
    } catch (e) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.divider(context),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: avatar + name + @handle + time
            Row(
              children: [
                // Avatar
                GestureDetector(
                  onTap: () => onUserTap?.call(post.userId),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.surfaceVariant(context),
                    backgroundImage: post.avatar.isNotEmpty
                        ? NetworkImage(post.avatar.startsWith('http')
                            ? post.avatar
                            : '$serverUrl${post.avatar}')
                        : null,
                    child: post.avatar.isEmpty
                        ? Text(
                            post.userName.isNotEmpty ? post.userName[0] : '?',
                            style: TextStyle(
                              color: AppColors.onSurfaceVariant(context),
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                // Name and handle
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => onUserTap?.call(post.userId),
                        child: Text(
                          post.userName,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.onBackground(context),
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Text(
                        '@${post.userName.toLowerCase().replaceAll(' ', '_')}',
                        style: TextStyle(
                          color: AppColors.subtitle(context),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                // Time
                Text(
                  _formatTime(post.createdAt),
                  style: TextStyle(
                    color: AppColors.subtitle(context),
                    fontSize: 12,
                  ),
                ),
                // Delete button (only for own posts)
                if (post.userId == currentUserId)
                  IconButton(
                    icon: Icon(
                      Icons.more_horiz,
                      color: AppColors.subtitle(context),
                      size: 20,
                    ),
                    onPressed: () => _showMenu(context),
                  ),
              ],
            ),

            // Content
            if (post.content.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                post.content,
                style: TextStyle(
                  color: AppColors.onBackground(context),
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
            ],

            // Media
            PostMedia(
              images: post.images,
              video: post.video,
              serverUrl: serverUrl,
            ),

            // Actions
            const SizedBox(height: 12),
            Row(
              children: [
                // Repost
                _buildActionButton(
                  context,
                  icon: Icons.repeat,
                  count: 0,
                  color: AppColors.onSurfaceVariant(context),
                  onTap: () => onRepost?.call(post.id),
                ),
                const SizedBox(width: 24),
                // Like
                _buildActionButton(
                  context,
                  icon: post.liked ? Icons.favorite : Icons.favorite_border,
                  count: post.likesCount,
                  color: post.liked
                      ? (isDark ? AppColors.primaryDarkMode : const Color(0xFFFF6B8B))
                      : AppColors.onSurfaceVariant(context),
                  onTap: () => onLike?.call(post.id),
                ),
                const SizedBox(width: 24),
                // Comment
                _buildActionButton(
                  context,
                  icon: Icons.chat_bubble_outline,
                  count: post.commentsCount,
                  color: AppColors.onSurfaceVariant(context),
                  onTap: () => onComment?.call(post.id),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required int count,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          if (count > 0) ...[
            const SizedBox(width: 4),
            Text(
              '$count',
              style: TextStyle(color: color, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  void _showMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('复制'),
              onTap: () {
                Navigator.pop(context);
                Clipboard.setData(ClipboardData(text: post.content));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已复制到剪贴板')),
                );
              },
            ),
            if (post.userId == currentUserId)
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('删除', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  onDelete?.call(post.id);
                },
              ),
          ],
        ),
      ),
    );
  }
}
