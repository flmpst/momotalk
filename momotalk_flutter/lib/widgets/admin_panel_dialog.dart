import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../theme/app_colors.dart';

class AdminPanelDialog extends StatefulWidget {
  final String serverUrl;
  final String token;
  final String currentUserId;

  const AdminPanelDialog({
    super.key,
    required this.serverUrl,
    required this.token,
    required this.currentUserId,
  });

  @override
  State<AdminPanelDialog> createState() => _AdminPanelDialogState();
}

class _AdminPanelDialogState extends State<AdminPanelDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _sessions = [];
  bool _loadingUsers = true;
  bool _loadingSessions = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadUsers();
    _loadSessions();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    try {
      final response = await http.get(
        Uri.parse('${widget.serverUrl}/api/admin/users'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        setState(() {
          _users = List<Map<String, dynamic>>.from(data);
          _loadingUsers = false;
        });
      } else {
        setState(() => _loadingUsers = false);
      }
    } catch (e) {
      debugPrint('加载用户列表失败: $e');
      setState(() => _loadingUsers = false);
    }
  }

  Future<void> _loadSessions() async {
    setState(() => _loadingSessions = true);
    try {
      final response = await http.get(
        Uri.parse('${widget.serverUrl}/api/admin/sessions'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      if (response.statusCode == 200) {
        final resp = jsonDecode(response.body);
        final data = resp is Map && resp.containsKey('data') ? resp['data'] : resp;
        setState(() {
          _sessions = List<Map<String, dynamic>>.from(data);
          _loadingSessions = false;
        });
      } else {
        setState(() => _loadingSessions = false);
      }
    } catch (e) {
      debugPrint('加载会话列表失败: $e');
      setState(() => _loadingSessions = false);
    }
  }

  Future<void> _changeRole(String userId, String role) async {
    try {
      final response = await http.put(
        Uri.parse('${widget.serverUrl}/api/admin/users/$userId/role'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode({'role': role}),
      );
      if (response.statusCode == 200) {
        _loadUsers();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('修改角色失败: ${response.statusCode}')),
          );
        }
      }
    } catch (e) {
      debugPrint('修改角色失败: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('修改角色失败: $e')),
        );
      }
    }
  }

  Future<void> _banUser(String userId, {String? duration}) async {
    try {
      final body = duration != null ? {'duration': duration} : {};
      await http.put(
        Uri.parse('${widget.serverUrl}/api/admin/users/$userId/ban'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.token}',
        },
        body: jsonEncode(body),
      );
      _loadUsers();
      _loadSessions();
    } catch (e) {
      debugPrint('封禁失败: $e');
    }
  }

  Future<void> _unbanUser(String userId) async {
    try {
      await http.put(
        Uri.parse('${widget.serverUrl}/api/admin/users/$userId/unban'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      _loadUsers();
    } catch (e) {
      debugPrint('解封失败: $e');
    }
  }

  Future<void> _kickSession(String sessionId) async {
    try {
      await http.delete(
        Uri.parse('${widget.serverUrl}/api/admin/sessions/$sessionId'),
        headers: {'Authorization': 'Bearer ${widget.token}'},
      );
      _loadSessions();
    } catch (e) {
      debugPrint('踢出会话失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.bg(context),
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 700,
        height: 500,
        child: Column(
          children: [
            Container(
              color: AppColors.primary(context),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Text('管理员面板',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabController,
              labelColor: AppColors.primary(context),
              unselectedLabelColor: AppColors.subtitle(context),
              tabs: const [
                Tab(text: '用户管理'),
                Tab(text: '在线会话'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildUserList(),
                  _buildSessionList(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserList() {
    if (_loadingUsers) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _loadUsers,
      child: ListView.builder(
        itemCount: _users.length,
        itemBuilder: (context, index) {
          final user = _users[index];
          final uid = user['id'] ?? '';
          final isSelf = uid == widget.currentUserId;
          final isBanned = user['banned'] == true;
          final role = user['role'] ?? 'user';
          return Card(
            color: AppColors.surface(context),
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: role == 'admin' ? Colors.amber : AppColors.primary(context),
                    radius: 20,
                    child: Text(
                      (user['name'] ?? '?')[0],
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(user['name'] ?? '',
                                style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.onBackground(context))),
                            if (role == 'admin')
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade700,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text('管理', style: TextStyle(color: Colors.white, fontSize: 10)),
                              ),
                            if (isBanned)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade700,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text('封禁', style: TextStyle(color: Colors.white, fontSize: 10)),
                              ),
                          ],
                        ),
                        Text('ID: ${user['friendCode'] ?? ''}',
                            style: TextStyle(fontSize: 11, color: AppColors.subtitle(context))),
                      ],
                    ),
                  ),
                  if (!isSelf) ...[
                    if (!isBanned)
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, color: AppColors.onBackground(context)),
                        onSelected: (value) {
                          if (value == 'ban') {
                            showDialog(
                              context: context,
                              builder: (ctx) => SimpleDialog(
                                title: Text('封禁 ${user['name']}'),
                                children: [
                                  SimpleDialogOption(
                                    onPressed: () { Navigator.pop(ctx); _banUser(uid, duration: '1h'); },
                                    child: const Text('1 小时'),
                                  ),
                                  SimpleDialogOption(
                                    onPressed: () { Navigator.pop(ctx); _banUser(uid, duration: '24h'); },
                                    child: const Text('24 小时'),
                                  ),
                                  SimpleDialogOption(
                                    onPressed: () { Navigator.pop(ctx); _banUser(uid, duration: '7d'); },
                                    child: const Text('7 天'),
                                  ),
                                  SimpleDialogOption(
                                    onPressed: () { Navigator.pop(ctx); _banUser(uid, duration: '30d'); },
                                    child: const Text('30 天'),
                                  ),
                                  SimpleDialogOption(
                                    onPressed: () { Navigator.pop(ctx); _banUser(uid); },
                                    child: const Text('永久封禁', style: TextStyle(color: Colors.red)),
                                  ),
                                ],
                              ),
                            );
                          } else if (value == 'set_admin') {
                            _changeRole(uid, 'admin');
                          } else if (value == 'set_user') {
                            _changeRole(uid, 'user');
                          }
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(value: 'ban', child: Text('封禁')),
                          if (role != 'admin')
                            const PopupMenuItem(value: 'set_admin', child: Text('设为管理员')),
                          if (role == 'admin')
                            const PopupMenuItem(value: 'set_user', child: Text('取消管理员')),
                        ],
                      ),
                    if (isBanned)
                      TextButton(
                        onPressed: () => _unbanUser(uid),
                        child: const Text('解封', style: TextStyle(color: Colors.green)),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSessionList() {
    if (_loadingSessions) return const Center(child: CircularProgressIndicator());
    if (_sessions.isEmpty) return const Center(child: Text('暂无在线会话'));
    return RefreshIndicator(
      onRefresh: _loadSessions,
      child: ListView.builder(
        itemCount: _sessions.length,
        itemBuilder: (context, index) {
          final session = _sessions[index];
          final sid = session['id'] ?? '';
          return Card(
            color: AppColors.surface(context),
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: ListTile(
              leading: Icon(Icons.devices, color: AppColors.primary(context)),
              title: Text('用户: ${session['userId'] ?? ''}',
                  style: TextStyle(color: AppColors.onBackground(context))),
              subtitle: Text(
                '设备: ${session['device'] ?? 'unknown'} | IP: ${session['remoteAddr'] ?? ''}',
                style: TextStyle(color: AppColors.subtitle(context), fontSize: 12),
              ),
              trailing: IconButton(
                icon: Icon(Icons.block, color: Colors.red.shade400),
                onPressed: () => _kickSession(sid),
                tooltip: '踢下线',
              ),
            ),
          );
        },
      ),
    );
  }
}
