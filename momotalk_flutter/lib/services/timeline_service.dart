import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../models/post.dart';

/// Timeline 社交功能服务
/// 封装所有与 Timeline 相关的 API 调用
/// 
/// 功能：
/// - 获取时间线（支持频道筛选、分页）
/// - 发布帖子（支持 Markdown、图片、视频）
/// - 点赞/取消点赞（toggle）
/// - 评论管理（获取/添加）
/// - 删除帖子
/// - 关注/取消关注
/// - 获取用户帖子列表
class TimelineService {
  final String serverUrl;
  final String token;

  TimelineService({required this.serverUrl, required this.token});

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer $token',
  };

  /// 解包后端响应，返回 data 字段（后端返回 {success, data} 格式）
  dynamic _unwrapResponse(http.Response response) {
    final resp = jsonDecode(response.body);
    if (resp is Map<String, dynamic> && resp.containsKey('success')) {
      return resp['data'];
    }
    return resp;
  }

  Future<List<Post>> getTimeline({String? channel, String? lastId, int limit = 20}) async {
    var url = '$serverUrl/api/timeline?limit=$limit';
    if (channel != null) url += '&channel=$channel';
    if (lastId != null) url += '&lastId=$lastId';

    final response = await http.get(Uri.parse(url), headers: _headers);
    if (response.statusCode == 200) {
      final data = _unwrapResponse(response) as List;
      return data.map((p) => Post.fromJson(p)).toList();
    }
    return [];
  }

  Future<bool> repost(String postId) async {
    final response = await http.post(
      Uri.parse('$serverUrl/api/posts'),
      headers: _headers,
      body: jsonEncode({'content': '', 'replyToPostId': postId}),
    );
    return response.statusCode == 200;
  }

  Future<Post?> createPost({
    required String content,
    List<String> images = const [],
    String video = '',
    String channel = 'PUBLIC',
    String replyToPostId = '',
  }) async {
    final response = await http.post(
      Uri.parse('$serverUrl/api/posts'),
      headers: _headers,
      body: jsonEncode({
        'content': content,
        'images': images,
        'video': video,
        'channel': channel,
        'replyToPostId': replyToPostId,
      }),
    );
    if (response.statusCode == 200) {
      final data = _unwrapResponse(response);
      return Post.fromJson(data);
    }
    return null;
  }

  Future<bool> toggleLike(String postId) async {
    final response = await http.post(
      Uri.parse('$serverUrl/api/posts/$postId/like'),
      headers: _headers,
    );
    return response.statusCode == 200;
  }

  Future<List<Comment>> getComments(String postId) async {
    final response = await http.get(
      Uri.parse('$serverUrl/api/posts/$postId/comments'),
      headers: _headers,
    );
    if (response.statusCode == 200) {
      final data = _unwrapResponse(response) as List;
      return data.map((c) => Comment.fromJson(c)).toList();
    }
    return [];
  }

  Future<Comment?> addComment(String postId, String content) async {
    final response = await http.post(
      Uri.parse('$serverUrl/api/posts/$postId/comments'),
      headers: _headers,
      body: jsonEncode({'content': content}),
    );
    if (response.statusCode == 200) {
      final data = _unwrapResponse(response);
      return Comment.fromJson(data);
    }
    return null;
  }

  Future<bool> deletePost(String postId) async {
    final response = await http.delete(
      Uri.parse('$serverUrl/api/posts/$postId'),
      headers: _headers,
    );
    return response.statusCode == 200;
  }

  Future<bool> follow(String userId) async {
    final response = await http.post(
      Uri.parse('$serverUrl/api/follow'),
      headers: _headers,
      body: jsonEncode({'followingId': userId}),
    );
    return response.statusCode == 200;
  }

  Future<bool> unfollow(String userId) async {
    final response = await http.delete(
      Uri.parse('$serverUrl/api/follow/$userId'),
      headers: _headers,
    );
    return response.statusCode == 200;
  }

  Future<List<Post>> getUserPosts(String userId) async {
    final response = await http.get(
      Uri.parse('$serverUrl/api/users/$userId/posts'),
      headers: _headers,
    );
    if (response.statusCode == 200) {
      final data = _unwrapResponse(response) as List;
      return data.map((p) => Post.fromJson(p)).toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getFollowing() async {
    final response = await http.get(
      Uri.parse('$serverUrl/api/following'),
      headers: _headers,
    );
    if (response.statusCode == 200) {
      final data = _unwrapResponse(response);
      return List<Map<String, dynamic>>.from(data);
    }
    return [];
  }

  Future<String> uploadFile(String filePath) async {
    var request = http.MultipartRequest('POST', Uri.parse('$serverUrl/api/upload'));
    request.headers['Authorization'] = 'Bearer $token';
    if (kIsWeb) {
      final resp = await http.get(Uri.parse(filePath));
      final name = filePath.split('/').last;
      request.files.add(http.MultipartFile.fromBytes('file', resp.bodyBytes, filename: name));
    } else {
      request.files.add(await http.MultipartFile.fromPath('file', filePath));
    }
    final response = await request.send();
    final body = await response.stream.bytesToString();
    if (response.statusCode == 200) {
      final resp = jsonDecode(body);
      if (resp is Map<String, dynamic> && resp.containsKey('success') && resp['data'] != null) {
        return resp['data']['url'] ?? '';
      }
      return resp['url'] ?? '';
    }
    return '';
  }
}
