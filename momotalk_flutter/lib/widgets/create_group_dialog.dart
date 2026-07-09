import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class CreateGroupDialog extends StatefulWidget {
  final List<Map<String, dynamic>> friendList;
  final Function(String, List<String>) onCreateGroup;

  const CreateGroupDialog({
    super.key,
    required this.friendList,
    required this.onCreateGroup,
  });

  @override
  State<CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<CreateGroupDialog> {
  late final TextEditingController _groupNameController;
  final Map<String, bool> _selectedMembers = {};

  @override
  void initState() {
    super.initState();
    _groupNameController = TextEditingController();
    for (final friend in widget.friendList) {
      final userId = friend['userId'] ?? friend['id'] ?? '';
      _selectedMembers[userId] = false;
    }
  }

  @override
  void dispose() {
    _groupNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
            Text(
              '新建群组',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.onSurface(context),
              ),
            ),
            const SizedBox(height: 20),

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
                const SizedBox(height: 5),
                TextField(
                  controller: _groupNameController,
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
            const SizedBox(height: 15),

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
                        itemCount: widget.friendList.length,
                        itemBuilder: (context, index) {
                          final friend = widget.friendList[index];
                          final userName = friend['userName'] ?? friend['name'] ?? 'Unknown';
                          final userId = friend['userId'] ?? friend['id'] ?? '';
                          final isSelected = _selectedMembers[userId] ?? false;

                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedMembers[userId] = !isSelected;
                              });
                            },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 5),
                              decoration: BoxDecoration(
                                color: isSelected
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
                                  const SizedBox(width: 10),
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AppColors.primary(context)
                                          : AppColors.surface(context),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AppColors.divider(context),
                                        width: 1,
                                      ),
                                    ),
                                    child: isSelected
                                        ? const Center(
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
                                  const SizedBox(width: 10),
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
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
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
                    '取消',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant(context),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () {
                    final selectedIds = _selectedMembers.entries
                        .where((entry) => entry.value)
                        .map((entry) => entry.key)
                        .toList();
                    widget.onCreateGroup(
                      _groupNameController.text.trim(),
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
                  child: const Text(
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
