// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'MoMoTalk';

  @override
  String get serverSelectTitle => 'MoMoTalk';

  @override
  String get serverSelectSubtitle => '请输入服务器地址:';

  @override
  String get serverSelectPlaceholder => 'http://1.2.3.4:3000';

  @override
  String get serverSelectConnect => '接入终端';

  @override
  String get serverSelectLogoText => 'S';

  @override
  String get loginTitle => 'MoMoTalk Terminal';

  @override
  String get loginNameLabel => '用户名';

  @override
  String get loginPasswordLabel => '密码';

  @override
  String get loginButton => '登 录';

  @override
  String get loginInProgress => '正在登录...';

  @override
  String get loginErrorEmpty => '姓名和密码都不能为空哦';

  @override
  String loginErrorLoginFailed(Object status) {
    return '登录失败: $status';
  }

  @override
  String loginErrorNetwork(Object error) {
    return '网络错误: $error';
  }

  @override
  String get loginRegisterLink => '第一次来？点我注册';

  @override
  String get chatInputPlaceholder => '输入消息...';

  @override
  String get chatSendButton => '发送';

  @override
  String get chatSelectChat => '请选择聊天';

  @override
  String get chatSettings => '设置';

  @override
  String get contactsAddFriend => '添加好友';

  @override
  String get contactsAddFriendPlaceholder => '输入好友邀请码';

  @override
  String get contactsAddButton => '添加';

  @override
  String get contactsCancelButton => '取消';

  @override
  String get contactsAddSuccess => '添加好友成功';

  @override
  String contactsAddFailed(Object error) {
    return '添加失败: $error';
  }

  @override
  String contactsAddException(Object error) {
    return '添加异常: $error';
  }

  @override
  String get contactsJoinGroup => '加入群组';

  @override
  String get contactsJoinGroupPlaceholder => '输入群组邀请码';

  @override
  String get contactsJoinButton => '加入';

  @override
  String get contactsJoinSuccess => '加入群组成功';

  @override
  String contactsJoinFailed(Object error) {
    return '加入失败: $error';
  }

  @override
  String contactsJoinException(Object error) {
    return '加入异常: $error';
  }

  @override
  String get contactsCreateGroup => '创建群组';

  @override
  String get contactsCreateButton => '创建';

  @override
  String get contactsCreateSuccess => '创建群组成功';

  @override
  String contactsCreateFailed(Object error) {
    return '创建失败: $error';
  }

  @override
  String contactsCreateException(Object error) {
    return '创建异常: $error';
  }

  @override
  String get profileName => '姓名';

  @override
  String get profileBio => '简介';

  @override
  String get profileFriendCode => '好友码';

  @override
  String get profileAvatar => '头像';

  @override
  String get profileSave => '保存';

  @override
  String get profileCancel => '取消';

  @override
  String get profileUpdateSuccess => '资料更新成功';

  @override
  String get profileUpdateFailed => '更新失败';

  @override
  String get settingsDarkMode => '深色模式';

  @override
  String get settingsLogout => '登出';

  @override
  String get settingsAbout => '关于';

  @override
  String get settingsVersion => '版本';
}
