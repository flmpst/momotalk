import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class GroupManageDialog extends StatefulWidget {
  final String groupId;
  final String groupName;
  final String groupCode;
  final String announcement;
  final bool isAdmin;
  final String currentUserId;
  final List<Map<String, dynamic>> members;
  final VoidCallback onLeaveGroup;
  final Function(String) onKickMember;
  final VoidCallback onDestroyGroup;
  final VoidCallback onRefreshMembers;
  final Function(String) onUpdateAnnouncement;
  final Function(String) onUpdateName;
  final Function(String, String)? onRoleChange;

  const GroupManageDialog({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.groupCode,
    required this.announcement,
    required this.isAdmin,
    required this.currentUserId,
    required this.members,
    required this.onLeaveGroup,
    required this.onKickMember,
    required this.onDestroyGroup,
    required this.onRefreshMembers,
    required this.onUpdateAnnouncement,
    required this.onUpdateName,
    this.onRoleChange,
  });

  @override
  State<GroupManageDialog> createState() => _GroupManageDialogState();
}

class _GroupManageDialogState extends State<GroupManageDialog> {
  late final TextEditingController _announcementController;
  late final TextEditingController _nameController;
  bool _isEditing = false;
  bool _isEditingName = false;

  @override
  void initState() {
    super.initState();
    _announcementController = TextEditingController(text: widget.announcement);
    _nameController = TextEditingController(text: widget.groupName);
  }

  @override
  void dispose() {
    _announcementController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final announcementController = _announcementController;
    final isEditing = _isEditing;

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.primary(context), width: 1),
      ),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.85 > 450 ? 450 : MediaQuery.of(context).size.width * 0.85,
        height: 580,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              '群组管理',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.onSurface(context),
              ),
            ),
            const SizedBox(height: 20),

            Container(
              height: 220,
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.divider(context),
                  width: 1,
                ),
              ),
              padding: const EdgeInsets.all(15),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '群组信息',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.onSurface(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '群名称',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.subtitle(context),
                              ),
                            ),
                            const SizedBox(height: 3),
                            if (!_isEditingName)
                              Row(
                                children: [
                                  Text(
                                    widget.groupName,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.onSurface(context),
                                    ),
                                  ),
                                  if (widget.isAdmin)
                                    GestureDetector(
                                      onTap: () => setState(() => _isEditingName = true),
                                      child: const Padding(
                                        padding: EdgeInsets.only(left: 5),
                                        child: Text('✏️', style: TextStyle(fontSize: 11)),
                                      ),
                                    ),
                                ],
                              ),
                            if (_isEditingName)
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _nameController,
                                      decoration: InputDecoration(
                                        hintText: '输入群名称',
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                      ),
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      widget.onUpdateName(_nameController.text.trim());
                                      setState(() => _isEditingName = false);
                                    },
                                    style: TextButton.styleFrom(minimumSize: const Size(40, 28), padding: const EdgeInsets.symmetric(horizontal: 8)),
                                    child: const Text('保存', style: TextStyle(fontSize: 11)),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      _nameController.text = widget.groupName;
                                      setState(() => _isEditingName = false);
                                    },
                                    style: TextButton.styleFrom(minimumSize: const Size(40, 28), padding: const EdgeInsets.symmetric(horizontal: 8)),
                                    child: const Text('取消', style: TextStyle(fontSize: 11)),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '邀请码',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.subtitle(context),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.groupCode,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary(context),
                              ),
                            ),
                          ],
                        ),
                      ),

                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: widget.groupCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('邀请码已复制')),
                          );
                        },
                        child: Container(
                          width: 35,
                          height: 35,
                          decoration: BoxDecoration(
                            color: AppColors.surface(context),
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(
                              color: AppColors.primary(context),
                              width: 1,
                            ),
                          ),
                          child: const Center(
                            child: Text(
                              '📋',
                              style: TextStyle(fontSize: 16),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),

              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '群公告',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.subtitle(context),
                        ),
                      ),
                      if (widget.isAdmin && !isEditing)
                        GestureDetector(
                          onTap: () {
                            setState(() => _isEditing = true);
                          },
                          child: const Padding(
                            padding: EdgeInsets.only(left: 5),
                            child: Text(
                              '✏️',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),

                  if (!isEditing)
                    Text(
                      widget.announcement.isEmpty ? '暂无公告' : widget.announcement,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant(context),
                      ),
                    ),

                  if (isEditing)
                    Column(
                      children: [
                        TextField(
                          controller: announcementController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: '输入群公告...',
                            hintStyle: TextStyle(
                              color: AppColors.subtitle(context),
                            ),
                            filled: true,
                            fillColor: AppColors.surface(context),
                            contentPadding: const EdgeInsets.all(10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(
                                color: AppColors.divider(context),
                                width: 1,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(
                                color: AppColors.primary(context),
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () {
                                announcementController.text = widget.announcement;
                                setState(() => _isEditing = false);
                              },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(50, 24),
                                backgroundColor: AppColors.surfaceVariant(context),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: Text(
                                '取消',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.onSurfaceVariant(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            TextButton(
                              onPressed: () {
                                final newAnnouncement =
                                    announcementController.text.trim();
                                widget.onUpdateAnnouncement(newAnnouncement);
                                setState(() => _isEditing = false);
                              },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(50, 24),
                                backgroundColor: AppColors.primary(context),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: const Text(
                                '保存',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '群成员 (${widget.members.length})',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant(context),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: widget.onRefreshMembers,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(60, 28),
                      backgroundColor: AppColors.surface(context),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: BorderSide(
                          color: AppColors.primary(context),
                          width: 1,
                        ),
                      ),
                    ),
                    child: Text(
                      '刷新',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.primary(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.divider(context),
                      width: 1,
                    ),
                  ),
                  child: ListView.builder(
                    itemCount: widget.members.length,
                    itemBuilder: (context, index) {
                      final member = widget.members[index];
                      final isCurrentUser = member['userId'] == widget.currentUserId;
                      final canKick = widget.isAdmin &&
                          !member['isAdmin'] &&
                          !isCurrentUser;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.divider(context),
                            width: 1,
                          ),
                        ),
                        height: 55,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 35,
                              height: 35,
                              decoration: BoxDecoration(
                                color: member['isAdmin']
                                    ? AppColors.primary(context)
                                    : AppColors.onSurfaceVariant(context),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  member['userName'][0],
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),

                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  member['userName'],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: member['isAdmin']
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: AppColors.onSurface(context),
                                  ),
                                ),
                                Text(
                                  member['isAdmin'] ? '管理员' : '成员',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: member['isAdmin']
                                        ? AppColors.primary(context)
                                        : AppColors.subtitle(context),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),

                            if (widget.isAdmin && !isCurrentUser && widget.onRoleChange != null) ...[
                              if (member['isAdmin'])
                                TextButton(
                                  onPressed: () => widget.onRoleChange!(member['userId'], 'MEMBER'),
                                  child: const Text('取消管理', style: TextStyle(fontSize: 11, color: Colors.orange)),
                                )
                              else
                                TextButton(
                                  onPressed: () => widget.onRoleChange!(member['userId'], 'ADMIN'),
                                  child: Text('设为管理', style: TextStyle(fontSize: 11, color: AppColors.primary(context))),
                                ),
                            ],
                            if (canKick)
                              TextButton(
                                onPressed: () => widget.onKickMember(member['userId']),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(50, 28),
                                  backgroundColor: AppColors.surface(context),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    side: BorderSide(
                                      color: AppColors.error(context),
                                      width: 1,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  '踢出',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.error(context),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),

        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                minimumSize: const Size(80, 35),
                backgroundColor: AppColors.surfaceVariant(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                '关闭',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant(context),
                ),
              ),
            ),
            const SizedBox(width: 10),
            TextButton(
              onPressed: widget.onLeaveGroup,
              style: TextButton.styleFrom(
                minimumSize: const Size(90, 35),
                backgroundColor: AppColors.surface(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: AppColors.error(context),
                    width: 1,
                  ),
                ),
              ),
              child: Text(
                '退出群组',
                style: TextStyle(
                  color: AppColors.error(context),
                ),
              ),
            ),
            if (widget.isAdmin) ...[
              const SizedBox(width: 10),
              TextButton(
                onPressed: widget.onDestroyGroup,
                style: TextButton.styleFrom(
                  minimumSize: const Size(90, 35),
                  backgroundColor: AppColors.error(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  '解散群组',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  ),
);
  }
}
