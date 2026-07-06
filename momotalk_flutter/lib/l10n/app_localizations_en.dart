// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'MoMoTalk';

  @override
  String get serverSelectTitle => 'MoMoTalk';

  @override
  String get serverSelectSubtitle => 'Please enter the server address:';

  @override
  String get serverSelectPlaceholder => 'http://1.2.3.4:3000';

  @override
  String get serverSelectConnect => 'Connect';

  @override
  String get serverSelectLogoText => 'S';

  @override
  String get loginTitle => 'MoMoTalk Terminal';

  @override
  String get loginNameLabel => 'Username:';

  @override
  String get loginPasswordLabel => 'Password:';

  @override
  String get loginButton => 'Login';

  @override
  String get loginInProgress => 'Verifying credentials...';

  @override
  String get loginErrorEmpty => 'Name and password cannot be empty';

  @override
  String loginErrorLoginFailed(Object status) {
    return 'Login failed: $status';
  }

  @override
  String loginErrorNetwork(Object error) {
    return 'Network error: $error';
  }

  @override
  String get loginRegisterLink => 'First time? Click to register';

  @override
  String get chatInputPlaceholder => 'Type a message...';

  @override
  String get chatSendButton => 'Send';

  @override
  String get chatSelectChat => 'Please select a chat';

  @override
  String get chatSettings => 'Settings';

  @override
  String get contactsAddFriend => 'Add Friend';

  @override
  String get contactsAddFriendPlaceholder => 'Enter friend invite code';

  @override
  String get contactsAddButton => 'Add';

  @override
  String get contactsCancelButton => 'Cancel';

  @override
  String get contactsAddSuccess => 'Friend added successfully';

  @override
  String contactsAddFailed(Object error) {
    return 'Failed to add: $error';
  }

  @override
  String contactsAddException(Object error) {
    return 'Add exception: $error';
  }

  @override
  String get contactsJoinGroup => 'Join Group';

  @override
  String get contactsJoinGroupPlaceholder => 'Enter group invite code';

  @override
  String get contactsJoinButton => 'Join';

  @override
  String get contactsJoinSuccess => 'Joined group successfully';

  @override
  String contactsJoinFailed(Object error) {
    return 'Failed to join: $error';
  }

  @override
  String contactsJoinException(Object error) {
    return 'Join exception: $error';
  }

  @override
  String get contactsCreateGroup => 'Create Group';

  @override
  String get contactsCreateButton => 'Create';

  @override
  String get contactsCreateSuccess => 'Group created successfully';

  @override
  String contactsCreateFailed(Object error) {
    return 'Failed to create: $error';
  }

  @override
  String contactsCreateException(Object error) {
    return 'Create exception: $error';
  }

  @override
  String get profileName => 'Name';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileFriendCode => 'Friend Code';

  @override
  String get profileAvatar => 'Avatar';

  @override
  String get profileSave => 'Save';

  @override
  String get profileCancel => 'Cancel';

  @override
  String get profileUpdateSuccess => 'Profile updated successfully';

  @override
  String get profileUpdateFailed => 'Update failed';

  @override
  String get settingsDarkMode => 'Dark Mode';

  @override
  String get settingsLogout => 'Logout';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsVersion => 'Version';
}
