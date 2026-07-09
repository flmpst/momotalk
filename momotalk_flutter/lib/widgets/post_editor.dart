import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import '../theme/app_colors.dart';

class PostEditor extends StatefulWidget {
  final Function(String content, String channel, List<String> images, String video) onPost;
  final Future<String> Function(String) uploadFile;

  const PostEditor({
    super.key,
    required this.onPost,
    required this.uploadFile,
  });

  @override
  State<PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<PostEditor> {
  final _controller = TextEditingController();
  String _channel = 'PUBLIC';
  final List<String> _selectedImages = [];
  String _selectedVideo = '';
  final _picker = ImagePicker();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary(context),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          '发布到${_channel == "PUBLIC" ? "公共频道" : _channel == "FRIENDS" ? "好友频道" : "频道"}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: _controller.text.trim().isEmpty && _selectedImages.isEmpty && _selectedVideo.isEmpty
                ? null
                : _handlePost,
            child: Text(
              '发布',
              style: TextStyle(
                color: _controller.text.trim().isEmpty && _selectedImages.isEmpty && _selectedVideo.isEmpty
                    ? Colors.white54
                    : Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Channel selector
            Row(
              children: [
                _buildChannelChip('PUBLIC', '公共频道'),
                const SizedBox(width: 8),
                _buildChannelChip('FRIENDS', '好友频道'),
              ],
            ),
            const SizedBox(height: 16),
            // Text input
            Expanded(
              child: TextField(
                controller: _controller,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: '分享你的想法...',
                  hintStyle: TextStyle(color: AppColors.subtitle(context)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.divider(context)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.primary(context)),
                  ),
                ),
                style: TextStyle(
                  color: AppColors.onBackground(context),
                  fontSize: 16,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 12),
            // Selected media preview
            if (_selectedImages.isNotEmpty || _selectedVideo.isNotEmpty)
              Container(
                height: 80,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    ..._selectedImages.asMap().entries.map((entry) =>
                      Stack(
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: AppColors.surfaceVariant(context),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: kIsWeb
                                  ? Image.network(
                                      entry.value,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(
                                        Icons.image,
                                        color: AppColors.subtitle(context),
                                      ),
                                    )
                                  : Image.file(
                                      File(entry.value),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(
                                        Icons.image,
                                        color: AppColors.subtitle(context),
                                      ),
                                    ),
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 12,
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedImages.removeAt(entry.key)),
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_selectedVideo.isNotEmpty)
                      Stack(
                        children: [
                          Container(
                            width: 120,
                            height: 80,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: AppColors.surfaceVariant(context),
                            ),
                            child: const Center(
                              child: Icon(Icons.videocam, size: 32, color: Colors.white),
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedVideo = ''),
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            // Bottom toolbar
            Row(
              children: [
                IconButton(
                  icon: Icon(Icons.image, color: AppColors.primary(context)),
                  onPressed: _pickImages,
                  tooltip: '添加图片',
                ),
                IconButton(
                  icon: Icon(Icons.videocam, color: AppColors.primary(context)),
                  onPressed: _pickVideo,
                  tooltip: '添加视频',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelChip(String value, String label) {
    final isSelected = _channel == value;
    return GestureDetector(
      onTap: () => setState(() => _channel = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary(context) : AppColors.surfaceVariant(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary(context) : AppColors.divider(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.onBackground(context),
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Future<void> _pickImages() async {
    final images = await _picker.pickMultiImage(maxWidth: 1080, imageQuality: 85);
    if (images.isNotEmpty) {
      setState(() {
        _selectedImages.addAll(images.map((x) => x.path));
      });
    }
  }

  Future<void> _pickVideo() async {
    final video = await _picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 60));
    if (video != null) {
      setState(() {
        _selectedVideo = video.path;
      });
    }
  }

  void _handlePost() async {
    // Upload images
    final uploadedImages = <String>[];
    for (final path in _selectedImages) {
      // Normalize path: remove file:/// prefix
      var filePath = path;
      if (filePath.startsWith('file:///')) {
        filePath = filePath.substring(7);
      }
      final url = await widget.uploadFile(filePath);
      if (url.isNotEmpty) uploadedImages.add(url);
    }

    // Upload video
    String uploadedVideo = '';
    if (_selectedVideo.isNotEmpty) {
      var videoPath = _selectedVideo;
      if (videoPath.startsWith('file:///')) {
        videoPath = videoPath.substring(7);
      }
      uploadedVideo = await widget.uploadFile(videoPath);
    }

    widget.onPost(_controller.text.trim(), _channel, uploadedImages, uploadedVideo);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
