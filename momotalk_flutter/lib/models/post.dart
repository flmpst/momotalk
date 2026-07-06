/// 帖子数据模型
/// 用于 Timeline 社交功能
/// 
/// 字段说明：
/// - id: 帖子唯一标识
/// - userId: 发帖用户 ID
/// - userName: 发帖用户名
/// - avatar: 用户头像 URL
/// - content: 帖子内容（支持 Markdown）
/// - images: 图片 URL 列表
/// - video: 视频 URL
/// - channel: 频道类型（PUBLIC/FRIENDS/USER:xxx/GROUP:xxx）
/// - replyToPostId: 回复的帖子 ID（可选）
/// - likesCount: 点赞数
/// - commentsCount: 评论数
/// - liked: 当前用户是否已点赞
/// - createdAt: 创建时间（ISO 8601 格式）
class Post {
  final String id;
  final String userId;
  final String userName;
  final String avatar;
  final String content;
  final List<String> images;
  final String video;
  final String channel;
  final String replyToPostId;
  final int likesCount;
  final int commentsCount;
  final bool liked;
  final String createdAt;

  Post({
    required this.id,
    required this.userId,
    required this.userName,
    this.avatar = '',
    this.content = '',
    this.images = const [],
    this.video = '',
    this.channel = 'PUBLIC',
    this.replyToPostId = '',
    this.likesCount = 0,
    this.commentsCount = 0,
    this.liked = false,
    required this.createdAt,
  });

  factory Post.fromJson(Map<String, dynamic> json) {
    return Post(
      id: json['id'] ?? '',
      userId: json['userId'] ?? '',
      userName: json['userName'] ?? '',
      avatar: json['avatar'] ?? '',
      content: json['content'] ?? '',
      images: List<String>.from(json['images'] ?? []),
      video: json['video'] ?? '',
      channel: json['channel'] ?? 'PUBLIC',
      replyToPostId: json['replyToPostId'] ?? '',
      likesCount: json['likesCount'] ?? 0,
      commentsCount: json['commentsCount'] ?? 0,
      liked: json['liked'] ?? false,
      createdAt: json['createdAt'] ?? '',
    );
  }
}

/// 评论数据模型
/// 用于帖子评论功能
/// 
/// 字段说明：
/// - id: 评论唯一标识
/// - userId: 评论用户 ID
/// - userName: 评论用户名
/// - avatar: 用户头像 URL
/// - content: 评论内容
/// - createdAt: 创建时间（ISO 8601 格式）
class Comment {
  final String id;
  final String userId;
  final String userName;
  final String avatar;
  final String content;
  final String createdAt;

  Comment({
    required this.id,
    required this.userId,
    required this.userName,
    this.avatar = '',
    required this.content,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id'] ?? '',
      userId: json['userId'] ?? '',
      userName: json['userName'] ?? '',
      avatar: json['avatar'] ?? '',
      content: json['content'] ?? '',
      createdAt: json['createdAt'] ?? '',
    );
  }
}
