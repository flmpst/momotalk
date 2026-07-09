import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

class RegisterPage extends StatefulWidget {
  final Function(String, String, VoidCallback)? onRegister;
  final VoidCallback? onBackToLogin;

  const RegisterPage({
    super.key,
    this.onRegister,
    this.onBackToLogin,
  });

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _passwordController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
              Text(
                '新用户注册',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary(context),
                ),
              ),
              const SizedBox(height: 15),

              TextField(
                controller: _nameController,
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

              TextField(
                controller: _passwordController,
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

              SizedBox(
                width: double.infinity,
                height: 45,
                child: ElevatedButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          final name = _nameController.text.trim();
                          final password = _passwordController.text.trim();

                          if (name.isEmpty || password.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('名字和密码都不能为空哦')),
                            );
                            return;
                          }

                          setState(() => _isLoading = true);
                          if (widget.onRegister != null) {
                            widget.onRegister!(name, password, () {
                              if (mounted) setState(() => _isLoading = false);
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    _isLoading ? '注册中...' : '确 认 入 职',
                    style: TextStyle(
                      color: AppColors.surface(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 15),

              GestureDetector(
                onTap: _isLoading ? null : widget.onBackToLogin,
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
