import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class SideBar extends StatelessWidget {
  final String myUserId;
  final String myUserName;
  final String myFriendCode;
  final String myAvatar;
  final String myBio;
  final String myRole;
  final String serverUrl;
  final int currentPage;
  final Function(int)? onPageChanged;
  final VoidCallback? onLogout;
  final VoidCallback? onAdminPanel;
  final VoidCallback? onDeviceManage;

  const SideBar({
    super.key,
    required this.myUserId,
    required this.myUserName,
    required this.myFriendCode,
    this.myAvatar = '',
    this.myBio = '',
    this.myRole = 'user',
    required this.serverUrl,
    this.currentPage = 0,
    this.onPageChanged,
    this.onLogout,
    this.onAdminPanel,
    this.onDeviceManage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      color: AppColors.sidebarBg(context),
      child: Column(
        children: [
          // 1. 用户信息头部
          Container(
            height: 160,
            color: AppColors.sidebarHeader(context),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 头像
                Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    color: AppColors.primary(context),
                    borderRadius: BorderRadius.circular(35),
                    border: Border.all(
                      color: Colors.white,
                      width: 3,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: myAvatar.isNotEmpty
                      ? Image.network(
                          myAvatar.startsWith('http') ? myAvatar : '$serverUrl$myAvatar',
                          width: 70,
                          height: 70,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              myUserName.isNotEmpty ? myUserName[0].toUpperCase() : '?',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            myUserName.isNotEmpty ? myUserName[0].toUpperCase() : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 12),
                // 用户名
                Text(
                  myUserName.isNotEmpty ? myUserName : '未登录',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                // 角色标识
                if (myRole == 'admin')
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade700,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      '管理员',
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                // 个性签名
                SizedBox(
                  width: 160,
                  child: Text(
                    myBio.isNotEmpty ? myBio : '还没有签名哦',
                    style: TextStyle(
                      color: AppColors.subtitle(context),
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          // 2. 菜单导航区
          Expanded(
            child: Column(
              children: [
                _buildMenuButton(context, '💬', '聊天', 0),
                _buildMenuButton(context, '📰', '动态', 1),
                _buildMenuButton(context, '👤', '我的', 2),
                _buildMenuButton(context, '📱', '设备', 3),
                if (myRole == 'admin')
                  _buildMenuButton(context, '⚙️', '管理', 4),
                const Spacer(), // 弹簧
              ],
            ),
          ),
          // 3. 底部退出区
          Container(
            height: 60,
            color: AppColors.sidebarBg(context),
            child: InkWell(
              onTap: onLogout,
              child: Row(
                children: [
                  const SizedBox(width: 20),
                  Text(
                    '✕',
                    style: TextStyle(
                      color: AppColors.error(context),
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 15),
                  const Text(
                    '退出登录',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuButton(BuildContext context, String icon, String label, int pageIndex) {
    return InkWell(
      onTap: () => onPageChanged?.call(pageIndex),
      child: Container(
        height: 50,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: currentPage == pageIndex
              ? AppColors.primary(context)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const SizedBox(width: 15),
            Text(
              icon,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: currentPage == pageIndex
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}