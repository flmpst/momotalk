import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class RegisterPage extends StatelessWidget {
  final Function(String, String)? onRegister;
  final VoidCallback? onBackToLogin;

  const RegisterPage({
    Key? key,
    this.onRegister,
    this.onBackToLogin,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final nameController = TextEditingController();
    final passwordController = TextEditingController();

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.85,
          ),
          child: SizedBox(
            width: 300,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 标题
              Text(
                '新用户注册',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary(context),
                ),
              ),
              const SizedBox(height: 15),

              // 用户名输入
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  hintText: '请输入用户名',
                  hintStyle: TextStyle(
                    color: AppColors.subtitle(context),
                  ),
                  filled: true,
                  fillColor: AppColors.surface(context),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: AppColors.border(context),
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
                  color: AppColors.onBackground(context),
                ),
              ),
              const SizedBox(height: 15),

              // 密码输入
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: '设置密码',
                  hintStyle: TextStyle(
                    color: AppColors.subtitle(context),
                  ),
                  filled: true,
                  fillColor: AppColors.surface(context),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: AppColors.border(context),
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
                  color: AppColors.onBackground(context),
                ),
              ),
              const SizedBox(height: 15),

              // 注册按钮
              SizedBox(
                width: double.infinity,
                height: 45,
                child: ElevatedButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    final password = passwordController.text.trim();

                    if (name.isEmpty || password.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('名字和密码都不能为空哦')),
                      );
                      return;
                    }

                    if (onRegister != null) {
                      onRegister!(name, password);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    '确 认 入 职',
                    style: TextStyle(
                      color: AppColors.surface(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 15),

              // 返回登录按钮
              GestureDetector(
                onTap: onBackToLogin,
                child: Text(
                  '已有账号？返回登录',
                  style: TextStyle(
                    color: AppColors.accent(context),
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}