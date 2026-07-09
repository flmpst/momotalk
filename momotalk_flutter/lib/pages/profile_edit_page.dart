import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../widgets/crop_page.dart';
import 'package:flutter/material.dart';

class ProfileEditPage extends StatefulWidget {
  final String myUserId;
  final String myUserName;
  final String myFriendCode;
  final String myAvatar;
  final String myBio;
  final String serverUrl;
  final String token;
  final Function(Map<String, dynamic>, Function) updateProfile;

  const ProfileEditPage({
    super.key,
    required this.myUserId,
    required this.myUserName,
    required this.myFriendCode,
    required this.myAvatar,
    required this.myBio,
    required this.serverUrl,
    required this.token,
    required this.updateProfile,
  });

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _passwordController;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.myUserName);
    _bioController = TextEditingController(text: widget.myBio);
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _uploadAvatar() async {
    final picker = ImagePicker();
    final XFile? picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    XFile file;
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: '裁剪头像',
            toolbarColor: AppColors.primary(context),
            toolbarWidgetColor: Colors.white,
            statusBarColor: AppColors.primary(context),
          ),
          IOSUiSettings(title: '裁剪头像'),
          WebUiSettings(context: context),
        ],
      );
      if (cropped == null) return;
      file = XFile(cropped.path);
    } on MissingPluginException {
      final result = await Navigator.push<XFile>(
        context,
        MaterialPageRoute(builder: (_) => CropPage(imagePath: picked.path)),
      );
      if (result == null) return;
      file = result;
    }

    setState(() => _isUploading = true);
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${widget.serverUrl}/api/upload'),
      );
      request.headers['Authorization'] = 'Bearer ${widget.token}';
      if (kIsWeb) {
        final bytes = await file.readAsBytes();
        request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: 'avatar.jpg'));
      } else {
        request.files.add(await http.MultipartFile.fromPath('file', file.path));
      }
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 200) {
        final raw = jsonDecode(response.body);
        final data = raw is Map && raw.containsKey('success') ? raw['data'] : raw;
        final avatarUrl = data['url'] as String?;
        if (avatarUrl != null && avatarUrl.isNotEmpty) {
          widget.updateProfile({'avatar': avatarUrl}, (success, result) {
            if (!success) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('头像更新失败')),
                );
              }
            }
          });
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('图片上传失败')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('上传出错: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _handleSave() {
    final updateData = <String, dynamic>{};

    if (_nameController.text != widget.myUserName) {
      updateData['name'] = _nameController.text;
    }

    if (_bioController.text != widget.myBio) {
      updateData['bio'] = _bioController.text;
    }

    if (_passwordController.text.isNotEmpty) {
      updateData['password'] = _passwordController.text;
    }

    if (updateData.isNotEmpty) {
      widget.updateProfile(updateData, (success, result) {
        if (success && result != null) {
          // 更新成功后的处理
          _passwordController.clear();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('资料更新成功')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('更新失败，请重试')),
          );
        }
      });
    }
  }

  void _handleReset() {
    setState(() {
      _nameController.text = widget.myUserName;
      _bioController.text = widget.myBio;
      _passwordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceVariant(context),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 20),

            // 头像显示区
            Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                color: AppColors.primary(context),
                borderRadius: BorderRadius.circular(65),
                border: Border.all(
                  color: AppColors.surface(context),
                  width: 4,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.myAvatar.isNotEmpty)
                    Image.network(
                      widget.myAvatar.startsWith('http')
                          ? widget.myAvatar
                          : '${widget.serverUrl}${widget.myAvatar}',
                      width: 130,
                      height: 130,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Text(
                        widget.myUserName.isNotEmpty
                            ? widget.myUserName[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: AppColors.surface(context),
                        ),
                      ),
                    )
                  else
                    Text(
                      widget.myUserName.isNotEmpty
                          ? widget.myUserName[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: AppColors.surface(context),
                      ),
                    ),
                  if (_isUploading)
                    Container(
                      color: Colors.black45,
                      child: const CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                  Positioned(
                    bottom: 8,
                    child: ElevatedButton(
                      onPressed: _isUploading ? null : _uploadAvatar,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(60, 22),
                        backgroundColor: AppColors.primaryLight(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: Text(
                        '更换头像',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.surface(context),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),

            // 资料卡片
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 30),
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                color: AppColors.surface(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.divider(context),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '个人资料修改',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.onBackground(context),
                    ),
                  ),
                  const SizedBox(height: 15),

                  // 名字输入
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '昵称',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.onSurfaceVariant(context),
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          hintText: '输入新名字...',
                          hintStyle: TextStyle(
                            color: AppColors.subtitle(context),
                          ),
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
                        style: TextStyle(
                          color: AppColors.onSurface(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),

                  // 签名输入
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '个人简介',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.onSurfaceVariant(context),
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _bioController,
                        decoration: InputDecoration(
                          hintText: '用一句话介绍自己...',
                          hintStyle: TextStyle(
                            color: AppColors.subtitle(context),
                          ),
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
                        style: TextStyle(
                          color: AppColors.onSurface(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),

                  // 密码修改
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '新密码 (不改请留空)',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.onSurfaceVariant(context),
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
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
                        style: TextStyle(
                          color: AppColors.onSurface(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),

                  // 保存按钮组
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _handleReset,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(60, 40),
                          backgroundColor: AppColors.surfaceVariant(context),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          '重置',
                          style: TextStyle(
                            color: AppColors.onSurfaceVariant(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _handleSave,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(100, 40),
                          backgroundColor: AppColors.primary(context),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          '确认保存',
                          style: TextStyle(
                            color: AppColors.surface(context),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),

            // 底部好友码
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 30),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.sidebarBg(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ID / 邀请码',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.subtitle(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.myFriendCode,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary(context),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: widget.myFriendCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已复制邀请码')),
                      );
                    },
                    child: const Text(
                      '📋',
                      style: TextStyle(fontSize: 20),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}