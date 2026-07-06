import '../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ServerSelectPage extends StatefulWidget {
  final Function(String) onServerConfirmed;

  const ServerSelectPage({
    Key? key,
    required this.onServerConfirmed,
  }) : super(key: key);

  @override
  State<ServerSelectPage> createState() => _ServerSelectPageState();
}

class _ServerSelectPageState extends State<ServerSelectPage> {
  final TextEditingController _urlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadLastServer();
  }

  Future<void> _loadLastServer() async {
    final prefs = await SharedPreferences.getInstance();
    final lastServer = prefs.getString('lastServer') ?? 'http://localhost:3000';
    setState(() {
      _urlController.text = lastServer;
    });
  }

  Future<void> _saveLastServer(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServer', url);
  }

  void _handleConnect() {
    print('🔗 [ServerSelect] 点击连接按钮');
    var host = _urlController.text.trim();
    print('🔗 [ServerSelect] 原始输入: "$host"');

    if (!host.startsWith('http')) {
      host = 'http://$host';
      print('🔗 [ServerSelect] 添加 http 前缀: "$host"');
    }
    if (host.endsWith('/')) {
      host = host.substring(0, host.length - 1);
      print('🔗 [ServerSelect] 移除尾部斜杠: "$host"');
    }

    print('🔗 [ServerSelect] 最终服务器地址: "$host"');
    print('🔗 [ServerSelect] 准备调用 onServerConfirmed 回调');

    _saveLastServer(host);
    widget.onServerConfirmed(host);

    print('🔗 [ServerSelect] onServerConfirmed 回调已调用');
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
            width: 320,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Logo区域
              Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.primary(context),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Center(
                      child: Text(
                        'S',
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                          color: AppColors.surface(context),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'MoMoTalk',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppColors.onBackground(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),

              // 输入区域
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '请输入服务器地址:',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onBackground(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _urlController,
                    decoration: InputDecoration(
                      hintText: 'http://1.2.3.4:3000',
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
                ],
              ),
              const SizedBox(height: 25),

              // 连接按钮
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _handleConnect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    '接入终端 (Connect)',
                    style: TextStyle(
                      color: AppColors.surface(context),
                      fontWeight: FontWeight.bold,
                    ),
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