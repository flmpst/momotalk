import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'MoMoTalk'**
  String get appTitle;

  /// No description provided for @serverSelectTitle.
  ///
  /// In en, this message translates to:
  /// **'MoMoTalk'**
  String get serverSelectTitle;

  /// No description provided for @serverSelectSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Please enter the server address:'**
  String get serverSelectSubtitle;

  /// No description provided for @serverSelectPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'http://1.2.3.4:3000'**
  String get serverSelectPlaceholder;

  /// No description provided for @serverSelectConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get serverSelectConnect;

  /// No description provided for @serverSelectLogoText.
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get serverSelectLogoText;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'MoMoTalk Terminal'**
  String get loginTitle;

  /// No description provided for @loginNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username:'**
  String get loginNameLabel;

  /// No description provided for @loginPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password:'**
  String get loginPasswordLabel;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginButton;

  /// No description provided for @loginInProgress.
  ///
  /// In en, this message translates to:
  /// **'Verifying credentials...'**
  String get loginInProgress;

  /// No description provided for @loginErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Name and password cannot be empty'**
  String get loginErrorEmpty;

  /// No description provided for @loginErrorLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'Login failed: {status}'**
  String loginErrorLoginFailed(Object status);

  /// No description provided for @loginErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network error: {error}'**
  String loginErrorNetwork(Object error);

  /// No description provided for @loginRegisterLink.
  ///
  /// In en, this message translates to:
  /// **'First time? Click to register'**
  String get loginRegisterLink;

  /// No description provided for @chatInputPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Type a message...'**
  String get chatInputPlaceholder;

  /// No description provided for @chatSendButton.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get chatSendButton;

  /// No description provided for @chatSelectChat.
  ///
  /// In en, this message translates to:
  /// **'Please select a chat'**
  String get chatSelectChat;

  /// No description provided for @chatSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get chatSettings;

  /// No description provided for @contactsAddFriend.
  ///
  /// In en, this message translates to:
  /// **'Add Friend'**
  String get contactsAddFriend;

  /// No description provided for @contactsAddFriendPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Enter friend invite code'**
  String get contactsAddFriendPlaceholder;

  /// No description provided for @contactsAddButton.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get contactsAddButton;

  /// No description provided for @contactsCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get contactsCancelButton;

  /// No description provided for @contactsAddSuccess.
  ///
  /// In en, this message translates to:
  /// **'Friend added successfully'**
  String get contactsAddSuccess;

  /// No description provided for @contactsAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to add: {error}'**
  String contactsAddFailed(Object error);

  /// No description provided for @contactsAddException.
  ///
  /// In en, this message translates to:
  /// **'Add exception: {error}'**
  String contactsAddException(Object error);

  /// No description provided for @contactsJoinGroup.
  ///
  /// In en, this message translates to:
  /// **'Join Group'**
  String get contactsJoinGroup;

  /// No description provided for @contactsJoinGroupPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Enter group invite code'**
  String get contactsJoinGroupPlaceholder;

  /// No description provided for @contactsJoinButton.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get contactsJoinButton;

  /// No description provided for @contactsJoinSuccess.
  ///
  /// In en, this message translates to:
  /// **'Joined group successfully'**
  String get contactsJoinSuccess;

  /// No description provided for @contactsJoinFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to join: {error}'**
  String contactsJoinFailed(Object error);

  /// No description provided for @contactsJoinException.
  ///
  /// In en, this message translates to:
  /// **'Join exception: {error}'**
  String contactsJoinException(Object error);

  /// No description provided for @contactsCreateGroup.
  ///
  /// In en, this message translates to:
  /// **'Create Group'**
  String get contactsCreateGroup;

  /// No description provided for @contactsCreateButton.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get contactsCreateButton;

  /// No description provided for @contactsCreateSuccess.
  ///
  /// In en, this message translates to:
  /// **'Group created successfully'**
  String get contactsCreateSuccess;

  /// No description provided for @contactsCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create: {error}'**
  String contactsCreateFailed(Object error);

  /// No description provided for @contactsCreateException.
  ///
  /// In en, this message translates to:
  /// **'Create exception: {error}'**
  String contactsCreateException(Object error);

  /// No description provided for @profileName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get profileName;

  /// No description provided for @profileBio.
  ///
  /// In en, this message translates to:
  /// **'Bio'**
  String get profileBio;

  /// No description provided for @profileFriendCode.
  ///
  /// In en, this message translates to:
  /// **'Friend Code'**
  String get profileFriendCode;

  /// No description provided for @profileAvatar.
  ///
  /// In en, this message translates to:
  /// **'Avatar'**
  String get profileAvatar;

  /// No description provided for @profileSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get profileSave;

  /// No description provided for @profileCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get profileCancel;

  /// No description provided for @profileUpdateSuccess.
  ///
  /// In en, this message translates to:
  /// **'Profile updated successfully'**
  String get profileUpdateSuccess;

  /// No description provided for @profileUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Update failed'**
  String get profileUpdateFailed;

  /// No description provided for @settingsDarkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get settingsDarkMode;

  /// No description provided for @settingsLogout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get settingsLogout;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
