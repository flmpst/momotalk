import 'dart:convert';
import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class ContactList extends StatefulWidget {
  final List<Map<String, dynamic>> modelData;
  final String myFriendCode;
  final String currentId;
  final bool isMobile;
  final int themeMode;
  final String serverUrl;
  final Function(String, String, Map<String, dynamic>)? onUserSelected;
  final VoidCallback? onAddContact;
  final VoidCallback? onFriendRequests;
  final VoidCallback? onJoinGroup;
  final VoidCallback? onCreateGroup;
  final VoidCallback? onLogout;
  final VoidCallback? onToggleTheme;
  final void Function(String)? onPinToggle;
  final void Function(String)? onMuteToggle;
  final VoidCallback? onSearch;
  final int friendRequestCount;

  const ContactList({
    super.key,
    required this.modelData,
    required this.myFriendCode,
    this.currentId = "",
    this.isMobile = false,
    this.themeMode = 0,
    required this.serverUrl,
    this.onUserSelected,
    this.onAddContact,
    this.onFriendRequests,
    this.onJoinGroup,
    this.onCreateGroup,
    this.onLogout,
    this.onToggleTheme,
    this.onPinToggle,
    this.onMuteToggle,
    this.onSearch,
    this.friendRequestCount = 0,
  });

  @override
  State<ContactList> createState() => _ContactListState();
}

class _ContactListState extends State<ContactList> {
  String _previewText(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is Map) {
        if (data['body'] is String && (data['body'] as String).isNotEmpty) {
          return data['body'];
        }
        if (data['names'] is List && (data['names'] as List).isNotEmpty) {
          return '[${(data['names'] as List).first}]';
        }
        if (data['files'] is List && (data['files'] as List).isNotEmpty) {
          return '[文件]';
        }
      }
    } catch (_) {}
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header
        Container(
          height: 70,
          color: AppColors.primary(context),
          child: Stack(
            children: [
              // Title and ID
              Positioned(
                left: 15,
                top: 0,
                bottom: 0,
                right: widget.isMobile ? 100 : 60,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MoMoTalk',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'ID: ${widget.myFriendCode}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              // Theme Mode Button (System/Light/Dark)
              Positioned(
                right: 52,
                top: 19,
                child: GestureDetector(
                  onTap: widget.onToggleTheme,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white),
                    ),
                    child: Center(
                      child: Icon(
                        widget.themeMode == 0
                            ? Icons.brightness_auto
                            : widget.themeMode == 1
                                ? Icons.light_mode
                                : Icons.dark_mode,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ),

              // Add Button with Menu
              Positioned(
                right: 12,
                top: 19,
                child: PopupMenuButton(
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      onTap: widget.onSearch,
                      child: const Text('搜索'),
                    ),
                    PopupMenuItem(
                      onTap: widget.onAddContact,
                      child: const Text('添加好友'),
                    ),
                    PopupMenuItem(
                      onTap: widget.onFriendRequests,
                      child: Row(
                        children: [
                          const Text('好友请求'),
                          if (widget.friendRequestCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${widget.friendRequestCount}',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      onTap: widget.onJoinGroup,
                      child: const Text('加入群组'),
                    ),
                    PopupMenuItem(
                      onTap: widget.onCreateGroup,
                      child: const Text('创建群组'),
                    ),
                  ],
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white),
                    ),
                    child: const Center(
                      child: Text(
                        '+',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          height: 0.9,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Contact List
        Expanded(
          child: ListView.builder(
            itemCount: widget.modelData.length,
            itemBuilder: (context, index) {
              final contact = widget.modelData[index];
              final isGroup = contact['type'] == 'GROUP';
              final isSelected = widget.currentId == (contact['convId'] ?? contact['targetId']);

              final isPinned = contact['pinned'] == true;
              final isMuted = contact['muted'] == true;

              return GestureDetector(
                onTap: () {
                  if (widget.onUserSelected != null) {
                    widget.onUserSelected!(
                      contact['convId'] ?? contact['targetId'] ?? '',
                      contact['name'] ?? '',
                      contact,
                    );
                  }
                },
                onLongPress: () {
                  final convId = contact['convId'] ?? '';
                  if (convId.isEmpty) return;
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(contact['name'] ?? ''),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            leading: Icon(isPinned ? Icons.push_pin : Icons.push_pin_outlined),
                            title: Text(isPinned ? '取消置顶' : '置顶对话'),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onPinToggle?.call(convId);
                            },
                          ),
                          ListTile(
                            leading: Icon(isMuted ? Icons.notifications_off : Icons.notifications),
                            title: Text(isMuted ? '取消静音' : '消息免打扰'),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onMuteToggle?.call(convId);
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
                child: Container(
                  color: isSelected
                      ? AppColors.primaryLight(context)
                      : AppColors.surface(context),
                  height: 70,
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      // Avatar
                      Stack(
                        children: [
                          Container(
                            width: 45,
                            height: 45,
                            decoration: BoxDecoration(
                              color: isGroup
                                  ? AppColors.primary(context)
                                  : AppColors.surfaceVariant(context),
                              shape: BoxShape.circle,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: (contact['avatar'] != null && (contact['avatar'] as String).isNotEmpty)
                                ? Image.network(
                                    (contact['avatar'] as String).startsWith('http')
                                        ? contact['avatar']
                                        : '${widget.serverUrl}${contact['avatar']}',
                                    width: 45,
                                    height: 45,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Center(
                                      child: Text(
                                        isGroup ? '👥' : ((contact['name'] ?? '?')[0]),
                                        style: TextStyle(fontSize: isGroup ? 20 : 18),
                                      ),
                                    ),
                                  )
                                : Center(
                                    child: Text(
                                      isGroup ? '👥' : ((contact['name'] ?? '?')[0]),
                                      style: TextStyle(fontSize: isGroup ? 20 : 18),
                                    ),
                                  ),
                          ),
                          if (!isGroup)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: contact['online'] == true ? const Color(0xFF4CAF50) : Colors.grey,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.surface(context), width: 2),
                                ),
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(width: 10),

                      // Name and last message
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    contact['name'],
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.onSurface(context),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isPinned)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(Icons.push_pin, size: 14, color: AppColors.primary(context)),
                                  ),
                                if (isMuted)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(Icons.notifications_off, size: 14, color: AppColors.onSurfaceVariant(context)),
                                  ),
                              ],
                            ),
                            Text(
                              _previewText(contact['lastMsgContent'] ?? ''),
                              style: TextStyle(
                                color: AppColors.onSurfaceVariant(context),
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),

                      // 未读数
                      if ((contact['unreadCount'] ?? 0) > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${contact['unreadCount']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}