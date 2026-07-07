import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_colors.dart';

class MessageSearchDelegate extends SearchDelegate<String?> {
  final String serverUrl;
  final String token;
  final String conversationId;

  MessageSearchDelegate({
    required this.serverUrl,
    required this.token,
    required this.conversationId,
  });

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () => query = '',
      ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  Future<List<Map<String, dynamic>>> _searchMessages() async {
    if (query.trim().isEmpty) return [];
    try {
      final uri = Uri.parse(
        '$serverUrl/api/search?type=MESSAGE&q=${Uri.encodeComponent(query.trim())}&conversationId=$conversationId&limit=30',
      );
      final response = await http.get(uri, headers: {'Authorization': 'Bearer $token'});
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        if (data is List) return data.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('消息搜索失败: $e');
    }
    return [];
  }

  @override
  Widget buildResults(BuildContext context) => _buildSearchResults(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildSearchResults(context);

  Widget _buildSearchResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return Center(
        child: Text('输入关键词搜索消息', style: TextStyle(color: AppColors.subtitle(context))),
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _searchMessages(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final messages = snapshot.data!;

        if (messages.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Text('未找到匹配的消息', style: TextStyle(color: AppColors.subtitle(context))),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: messages.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final m = messages[index];
            final sender = m['sender'] is Map ? m['sender'] as Map : {};
            final senderName = sender['name'] as String? ?? m['senderName'] as String? ?? '';
            final content = m['content'] as String? ?? '';
            final createdAt = m['createdAt'] as String? ?? '';
            final msgId = m['id'] as String? ?? '';

            return ListTile(
              leading: CircleAvatar(
                child: Text(senderName.isNotEmpty ? senderName[0].toUpperCase() : '?'),
              ),
              title: Text(
                content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('$senderName · $createdAt'),
              onTap: () => close(context, msgId),
            );
          },
        );
      },
    );
  }
}
