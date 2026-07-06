import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class GroupManageDialog extends StatelessWidget {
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
  final Function(String, String)? onRoleChange;

  const GroupManageDialog({
    Key? key,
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
    this.onRoleChange,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final announcementController = TextEditingController(text: announcement);
    final isEditingAnnouncement = ValueNotifier(false);

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.primary(context), width: 1),
      ),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.85 > 450 ? 450 : MediaQuery.of(context).size.width * 0.85,
        height: 550,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // 标题
            Text(
              '群组管理',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.onSurface(context),
              ),
            ),
            SizedBox(height: 20),

            // 群组信息卡片
            Container(
              height: 160,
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
                  // 群组信息标题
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
                  SizedBox(height: 10),

                  // 群名称和邀请码
                  Row(
                    children: [
                      // 群名称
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
                            SizedBox(height: 3),
                            Text(
                              groupName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.onSurface(context),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 邀请码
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
                            SizedBox(height: 3),
                            Text(
                              groupCode,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary(context),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 复制按钮
                      GestureDetector(
                        onTap: () {
                          // 复制邀请码逻辑
                          print('复制邀请码: $groupCode');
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
                          child: Center(
                            child: Text(
                              '📋',
                              style: TextStyle(fontSize: 16),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 15),

              // 群公告区域
              ValueListenableBuilder<bool>(
                valueListenable: isEditingAnnouncement,
                builder: (context, editing, child) {
                  return Column(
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
                          if (isAdmin && !editing)
                            GestureDetector(
                              onTap: () {
                                isEditingAnnouncement.value = true;
                              },
                              child: Padding(
                                padding: EdgeInsets.only(left: 5),
                                child: Text(
                                  '✏️',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                        ],
                      ),
                      SizedBox(height: 3),

                      if (!editing)
                        Text(
                          announcement.isEmpty ? '暂无公告' : announcement,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.onSurfaceVariant(context),
                          ),
                        ),

                      if (editing)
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
                            SizedBox(height: 5),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    announcementController.text = announcement;
                                    isEditingAnnouncement.value = false;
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
                                SizedBox(width: 5),
                                TextButton(
                                  onPressed: () {
                                    final newAnnouncement =
                                        announcementController.text.trim();
                                    onUpdateAnnouncement(newAnnouncement);
                                    isEditingAnnouncement.value = false;
                                  },
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(50, 24),
                                    backgroundColor: AppColors.primary(context),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  child: Text(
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
                  );
                },
              ),
            ],
          ),
        ),
        SizedBox(height: 15),

        // 成员列表
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '群成员 (${members.length})',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant(context),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: onRefreshMembers,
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
              SizedBox(height: 5),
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
                    itemCount: members.length,
                    itemBuilder: (context, index) {
                      final member = members[index];
                      final isCurrentUser = member['userId'] == currentUserId;
                      final canKick = isAdmin &&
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
                            // 头像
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
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: 10),

                            // 用户信息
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

                            // 管理员/成员切换
                            if (isAdmin && !isCurrentUser && onRoleChange != null) ...[
                              if (member['isAdmin'])
                                TextButton(
                                  onPressed: () => onRoleChange!(member['userId'], 'MEMBER'),
                                  child: Text('取消管理', style: TextStyle(fontSize: 11, color: Colors.orange)),
                                )
                              else
                                TextButton(
                                  onPressed: () => onRoleChange!(member['userId'], 'ADMIN'),
                                  child: Text('设为管理', style: TextStyle(fontSize: 11, color: AppColors.primary(context))),
                                ),
                            ],
                            // 踢出按钮
                            if (canKick)
                              TextButton(
                                onPressed: () => onKickMember(member['userId']),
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
        SizedBox(height: 15),

        // 操作按钮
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
            SizedBox(width: 10),
            TextButton(
              onPressed: onLeaveGroup,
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
            if (isAdmin) ...[
              SizedBox(width: 10),
              TextButton(
                onPressed: onDestroyGroup,
                style: TextButton.styleFrom(
                  minimumSize: const Size(90, 35),
                  backgroundColor: AppColors.error(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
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