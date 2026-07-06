import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_colors.dart';

class DeviceManageDialog extends StatefulWidget {
  final String serverUrl;
  final String token;

  const DeviceManageDialog({
    super.key,
    required this.serverUrl,
    required this.token,
  });

  @override
  State<DeviceManageDialog> createState() => _DeviceManageDialogState();
}

class _DeviceManageDialogState extends State<DeviceManageDialog> {
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _loading = true);
    try {
      final response = await http.get(
        Uri.parse('${widget.serverUrl}/api/sessions'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        setState(() {
          _sessions = List<Map<String, dynamic>>.from(data);
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      debugPrint('[Device] load sessions error: $e');
      setState(() => _loading = false);
    }
  }

  Future<void> _kickSession(String sessionId) async {
    try {
      final response = await http.delete(
        Uri.parse('${widget.serverUrl}/api/sessions/$sessionId'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        _loadSessions();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('踢出设备失败: ${response.statusCode}')),
        );
      }
    } catch (e) {
      debugPrint('[Device] kick error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('踢出设备失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.bg(context),
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 500,
        height: 400,
        child: Column(
          children: [
            Container(
              color: AppColors.primary(context),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.devices, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  const Text('我的设备',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_sessions.isEmpty)
              const Expanded(child: Center(child: Text('暂无在线设备')))
            else
              Expanded(
                child: ListView.builder(
                  itemCount: _sessions.length,
                  itemBuilder: (context, index) {
                    final s = _sessions[index];
                    return Card(
                      color: AppColors.surface(context),
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: ListTile(
                        leading: Icon(Icons.devices, color: AppColors.primary(context)),
                        title: Text('设备: ${s['device'] ?? 'unknown'}',
                            style: TextStyle(color: AppColors.onBackground(context))),
                        subtitle: Text('IP: ${s['remoteAddr'] ?? ''} | 连接: ${s['connected'] ?? ''}',
                            style: TextStyle(color: AppColors.subtitle(context), fontSize: 12)),
                        trailing: IconButton(
                          icon: Icon(Icons.block, color: Colors.red.shade400),
                          onPressed: () => _kickSession(s['id'] ?? ''),
                          tooltip: '踢下线',
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
