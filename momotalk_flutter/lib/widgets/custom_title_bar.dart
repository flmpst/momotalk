import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class CustomTitleBar extends StatelessWidget {
  final VoidCallback onLogout;
  final VoidCallback onMinimize;
  final VoidCallback onClose;
  final bool isMobile;

  const CustomTitleBar({
    Key? key,
    required this.onLogout,
    required this.onMinimize,
    required this.onClose,
    this.isMobile = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      color: AppColors.primary(context),
      child: Row(
        children: [
          // 登出按钮
          if (isMobile)
            GestureDetector(
              onTap: onLogout,
              child: Container(
                width: 60,
                height: 32,
                alignment: Alignment.center,
                child: const Text(
                  '退出',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ),
            ),

          // 弹簧
          Expanded(child: Container()),

          // 最小化按钮
          GestureDetector(
            onTap: onMinimize,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                width: 46,
                height: 32,
                color: Colors.transparent,
                alignment: Alignment.center,
                child: const Text(
                  '─',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),

          // 关闭按钮
          GestureDetector(
            onTap: onClose,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                width: 46,
                height: 32,
                color: Colors.transparent,
                alignment: Alignment.center,
                child: const Text(
                  '✕',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}