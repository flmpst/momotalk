import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class CreateGroupDialog extends StatelessWidget {
  final List<Map<String, dynamic>> friendList;
  final Function(String, List<String>) onCreateGroup;

  const CreateGroupDialog({
    Key? key,
    required this.friendList,
    required this.onCreateGroup,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final groupNameController = TextEditingController();
    final selectedMembers = <String, bool>{};

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.primary(context), width: 1),
      ),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.85 > 400 ? 400 : MediaQuery.of(context).size.width * 0.85,
        height: 500,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // 标题
            Text(
              '新建群组',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.onSurface(context),
              ),
            ),
            SizedBox(height: 20),

            // 群组名称输入
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '群组名称',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant(context),
                  ),
                ),
                SizedBox(height: 5),
                TextField(
                  controller: groupNameController,
                  decoration: InputDecoration(
                    hintText: '输入群组名称...',
                    hintStyle: TextStyle(color: AppColors.subtitle(context)),
                    filled: true,
                    fillColor: AppColors.surfaceVariant(context),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 16,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: AppColors.divider(context),
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: AppColors.primary(context),
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 15),

            // 成员选择
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '选择成员',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant(context),
                    ),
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
                        itemCount: friendList.length,
                        itemBuilder: (context, index) {
                          final friend = friendList[index];
                          final userName = friend['userName'] ?? friend['name'] ?? 'Unknown';
                          final userId = friend['userId'] ?? friend['id'] ?? '';
                          
                          selectedMembers[userId] ??= false;

                          return GestureDetector(
                            onTap: () {
                              selectedMembers[userId] =
                                  !selectedMembers[userId]!;
                              (context as Element).markNeedsBuild();
                            },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              decoration: BoxDecoration(
                                color: selectedMembers[friend['userId']]!
                                    ? AppColors.primary(context)
                                    : AppColors.surface(context),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppColors.divider(context),
                                  width: 1,
                                ),
                              ),
                              height: 50,
                              child: Row(
                                children: [
                                  SizedBox(width: 10),
                                  // 复选框
                                  Container(
                                                                      width: 20,
                                                                      height: 20,
                                                                      decoration: BoxDecoration(
                                                                        color: selectedMembers[userId]!
                                                                            ? AppColors.primary(context)
                                                                            : AppColors.surface(context),
                                                                        borderRadius: BorderRadius.circular(10),
                                                                        border: Border.all(
                                                                          color: AppColors.divider(context),
                                                                          width: 1,
                                                                        ),
                                                                      ),
                                                                      child: selectedMembers[userId]!
                                                                          ? Center(
                                                                              child: Text(
                                                                                '✓',
                                                                                style: TextStyle(
                                                                                  color: Colors.white,
                                                                                  fontWeight: FontWeight.bold,
                                                                                ),
                                                                              ),
                                                                            )
                                                                          : null,
                                                                    ),
                                                                    SizedBox(width: 10),
                                  
                                                                    // 头像
                                                                    Container(
                                                                      width: 35,
                                                                      height: 35,
                                                                      decoration: BoxDecoration(
                                                                        color: AppColors.onSurfaceVariant(context),
                                                                        shape: BoxShape.circle,
                                                                      ),
                                                                      child: Center(
                                                                        child: Text(
                                                                          userName.isNotEmpty ? userName[0] : '?',
                                                                          style: TextStyle(
                                                                            color: Colors.white,
                                                                            fontWeight: FontWeight.bold,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    SizedBox(width: 10),
                                                                    // 名字
                                                                    Expanded(
                                                                      child: Text(
                                                                        userName,
                                                                        style: TextStyle(
                                                                          fontSize: 14,
                                                                          color: AppColors.onSurface(context),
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
                  ),
                ],
              ),
            ),
            SizedBox(height: 15),

            // 按钮组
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
                    '取消',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant(context),
                    ),
                  ),
                ),
                SizedBox(width: 10),
                TextButton(
                  onPressed: () {
                    final selectedIds = selectedMembers.entries
                        .where((entry) => entry.value)
                        .map((entry) => entry.key)
                        .toList();
                    onCreateGroup(
                      groupNameController.text.trim(),
                      selectedIds,
                    );
                    Navigator.of(context).pop();
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(80, 35),
                    backgroundColor: AppColors.primary(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    '创建',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}