import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class EmptyState extends StatelessWidget {
  final VoidCallback? onCreatePost;

  const EmptyState({super.key, this.onCreatePost});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '✿',
            style: TextStyle(
              fontSize: 64,
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.primaryDarkMode
                  : AppColors.primary(context),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'FruLink',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.onBackground(context),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '暂时没有帖子',
            style: TextStyle(
              fontSize: 16,
              color: AppColors.subtitle(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '发布第一条帖子吧！',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.subtitle(context),
            ),
          ),
          if (onCreatePost != null) ...[
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onCreatePost,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary(context),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('发布帖子'),
            ),
          ],
        ],
      ),
    );
  }
}
