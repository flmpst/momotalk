import '../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class LoginPage extends StatefulWidget {
  final String serverUrl;
  final Function(Map<String, dynamic>, String) onLoginSuccess;
  final VoidCallback onGoToRegister;

  const LoginPage({
    Key? key,
    required this.serverUrl,
    required this.onLoginSuccess,
    required this.onGoToRegister,
  }) : super(key: key);

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  String _errorMessage = '';
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedName = prefs.getString('userName') ?? '';
      
      if (savedName.isNotEmpty) {
        setState(() {
          _nameController.text = savedName;
        });
      }
    } catch (e) {
      print('加载保存的用户名失败: $e');
    }
  }

  String _encodePassword(String password) {
    return String.fromCharCodes(password.codeUnits.map((c) => c + 1));
  }

  String _decodePassword(String hash) {
    return String.fromCharCodes(hash.codeUnits.map((c) => c - 1));
  }

  Future<void> _handleLogin() async {
    final name = _nameController.text.trim();
    final password = _passwordController.text.trim();

    if (name.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = '姓名和密码都不能为空哦';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      // 真实的网络请求
      final response = await http.post(
        Uri.parse('${widget.serverUrl}/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'name': name, 'password': password}),
      );

      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        // 后端返回 {success: true, data: {id, name, token, friendCode}}
        final user = resp['success'] == true ? resp['data'] : resp;
        print('🔑 [Login] 登录响应: $resp');
        print('🔑 [Login] 解包后 user: $user');
        print('🔑 [Login] user token: ${user['token']}');
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
          // 登录成功，保存用户名（方便下次输入）
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('userName', name);
          } catch (e) {
            print('保存用户名失败: $e');
          }
          widget.onLoginSuccess(user, widget.serverUrl);
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = '登录失败: ${response.statusCode}';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '网络错误: $e';
        });
      }
    }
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
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 标题
              Text(
                'MoMoTalk Terminal',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary(context),
                ),
              ),
              const SizedBox(height: 20),

              // 用户名输入
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '用户名',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.onBackground(context),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    height: 45,
                    decoration: BoxDecoration(
                      color: AppColors.surface(context),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.border(context),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: TextField(
                      controller: _nameController,
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.onBackground(context),
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),

              // 密码输入
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '密码',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.onBackground(context),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    height: 45,
                    decoration: BoxDecoration(
                      color: AppColors.surface(context),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.border(context),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: TextField(
                      controller: _passwordController,
                      obscureText: true,
                      obscuringCharacter: '●',
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.onBackground(context),
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _handleLogin(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 登录按钮
              SizedBox(
                width: double.infinity,
                height: 45,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? Text(
                          '正在登录...',
                          style: TextStyle(
                            color: AppColors.surface(context),
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : Text(
                          '登 录',
                          style: TextStyle(
                            color: AppColors.surface(context),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              // 错误信息
              if (_errorMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _errorMessage,
                    style: TextStyle(
                      color: AppColors.error(context),
                      fontSize: 12,
                    ),
                  ),
                ),

              // 注册按钮
              TextButton(
                onPressed: widget.onGoToRegister,
                child: Text(
                  '第一次来？点我注册',
                  style: TextStyle(
                    color: AppColors.accent(context),
                    fontSize: 12,
                    decoration: TextDecoration.underline,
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