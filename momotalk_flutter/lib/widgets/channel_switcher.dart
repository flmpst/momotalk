import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class ChannelSwitcher extends StatelessWidget {
  final String currentChannel;
  final List<Map<String, dynamic>> channels;
  final Function(String) onChannelChanged;

  const ChannelSwitcher({
    super.key,
    required this.currentChannel,
    required this.channels,
    required this.onChannelChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildChannelItem(context, '', '全部', null),
          const SizedBox(width: 8),
          _buildChannelItem(context, 'FRIENDS', '好友', null),
          const SizedBox(width: 8),
          _buildChannelItem(context, 'FOLLOWING', '关注', null),
          const SizedBox(width: 8),
          _buildChannelItem(context, 'MY_POSTS', '自己', null),
          const SizedBox(width: 8),
          ...channels.map((ch) => Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _buildChannelItem(
              context,
              'USER:${ch['userId'] ?? ''}',
              ch['userName'] ?? '',
              ch['avatar'],
            ),
          )),
        ],
      ),
    );
  }

  Widget _buildChannelItem(BuildContext context, String id, String name, String? avatar) {
    final isSelected = currentChannel == id;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => onChannelChanged(id),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected
                    ? (AppColors.primary(context))
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: avatar != null && avatar.isNotEmpty
                ? CircleAvatar(
                    radius: 18,
                    backgroundImage: NetworkImage(avatar),
                  )
                : CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.surfaceVariant(context),
                    child: Text(
                      name.isNotEmpty ? name[0] : '?',
                      style: TextStyle(
                        color: AppColors.onSurfaceVariant(context),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 2),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: isSelected
                  ? AppColors.primary(context)
                  : AppColors.subtitle(context),
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          if (isSelected)
            Container(
              width: 3,
              height: 3,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary(context),
              ),
            ),
        ],
      ),
    );
  }
}
