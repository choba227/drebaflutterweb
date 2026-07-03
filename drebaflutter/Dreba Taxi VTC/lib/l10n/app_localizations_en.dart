// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Taxi DREBA';

  @override
  String get settings => 'Settings';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get notifications => 'Notifications';

  @override
  String get settingsSectionPreferences => 'Preferences';

  @override
  String get settingsEmailNotificationsTitle => 'Email notifications';

  @override
  String get settingsEmailNotificationsSubtitle =>
      'Receive notifications about your bookings';

  @override
  String get settingsSmsNotificationsTitle => 'SMS notifications';

  @override
  String get settingsSmsNotificationsSubtitle =>
      'Receive SMS for confirmations';

  @override
  String get settingsPushNotificationsTitle => 'Push notifications';

  @override
  String get settingsPushNotificationsSubtitle =>
      'Receive real-time notifications';

  @override
  String get settingsChooseLanguage => 'Choose language';

  @override
  String get settingsChooseTheme => 'Choose theme';

  @override
  String get language => 'Language';

  @override
  String get languageFrench => 'French';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageHausa => 'Hausa';

  @override
  String get languageArabic => 'Arabic';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get logout => 'Logout';

  @override
  String get back => 'Back';

  @override
  String get ok => 'OK';

  @override
  String get cancel => 'Cancel';

  @override
  String get settingsSectionRides => 'Ride acceptance';

  @override
  String get settingsRideSettings => 'Ride acceptance settings';

  @override
  String get settingsRideSettingsSubtitle =>
      'Radius, sounds, vibration, auto navigation';

  @override
  String get settingsSectionAccount => 'Account';

  @override
  String get settingsEditProfile => 'Edit profile';

  @override
  String get settingsEditProfileSubtitle => 'Manage your personal information';

  @override
  String get settingsChangePassword => 'Change password';

  @override
  String get settingsChangePin => 'Change local password';

  @override
  String get settingsChangePasswordSubtitle =>
      'Update your Dreba password (phone, Google and email)';

  @override
  String get settingsChangePinSubtitle => 'Update your password (phone sign-in)';

  @override
  String get settingsSectionSecurity => 'Security';

  @override
  String get settingsMfaTitle => 'Two-factor authentication (SMS)';

  @override
  String get settingsMfaSubtitle =>
      'SMS code in addition to password or sign-in';

  @override
  String get settingsSectionHelp => 'Help & Support';

  @override
  String get settingsChatSupport => 'Chat support';

  @override
  String get settingsChatSupportSubtitle => 'Chat with our team';

  @override
  String get settingsContactUs => 'Contact us';

  @override
  String get settingsContactUsSubtitle => 'Customer support';

  @override
  String get logoutConfirmTitle => 'Logout';

  @override
  String get logoutConfirmMessage => 'Are you sure you want to log out?';

  @override
  String get logoutButton => 'Log out';

  @override
  String get notificationsEnabledTitle => 'Notifications enabled';

  @override
  String get notificationsEnabledBody =>
      'You will now receive real-time updates about your Taxi DREBA rides.';

  @override
  String get mfaLoginRequired =>
      'Sign in with Google, email or SMS to enable two-factor authentication.';

  @override
  String get mfaAlreadyEnabled =>
      'Two-factor authentication (SMS) is already enabled.';

  @override
  String get mfaDialogTitle => 'Two-factor authentication (SMS)';

  @override
  String get mfaPhoneHint =>
      'Enter the number that will receive the verification code (8 digits).';

  @override
  String get mfaSendCode => 'Send code';

  @override
  String get mfaInvalidPhone => 'Invalid number (8 digits).';

  @override
  String get mfaEnabledSuccess => 'Two-factor authentication (SMS) enabled.';

  @override
  String get changePasswordTitle => 'Change password';

  @override
  String get changePasswordHint =>
      'Enter your current password then the new one.';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmPassword => 'Confirm new password';

  @override
  String get passwordMinLength => 'New password must be at least 6 characters.';

  @override
  String get passwordMismatch => 'Passwords do not match.';

  @override
  String get passwordChangeSuccess => 'Password changed successfully.';

  @override
  String get oldPin => 'Current password';

  @override
  String get newPin => 'New password';

  @override
  String get confirmPin => 'Confirm new password';

  @override
  String get pinMismatch => 'Passwords do not match';

  @override
  String get pinMinLength => 'Password must be at least 4 characters';

  @override
  String get sessionNotFound => 'Session not found. Please sign in again.';

  @override
  String get accountNotFound => 'Account not found.';

  @override
  String get oldPinIncorrect => 'Current password incorrect.';

  @override
  String get pinChangeSuccess => 'Password changed successfully.';

  @override
  String get change => 'Change';

  @override
  String get tabHome => 'Home';

  @override
  String get tabFavorites => 'Favorites';

  @override
  String get tabWallet => 'Wallet';

  @override
  String get tabHistory => 'History';

  @override
  String get tabObjects => 'Objects';

  @override
  String get tabProfile => 'Profile';

  @override
  String get myAccount => 'My Account';

  @override
  String get sessionNotFoundShort => 'Session not found';

  @override
  String get reconnectToSeeBookings =>
      'Please sign in again to see your bookings.';

  @override
  String get signIn => 'Sign in';

  @override
  String get bookingCancelledPenalty =>
      'Booking cancelled. 100 FCFA penalty applied.';

  @override
  String get backToWaiting => 'Back to waiting';

  @override
  String get followRide => 'Follow ride';

  @override
  String get forSomeone => 'For someone';

  @override
  String get statusPending => 'Pending';

  @override
  String get statusAccepted => 'Accepted';

  @override
  String get statusInProgress => 'In progress';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get driverTabHome => 'Home';

  @override
  String get driverTabRequests => 'Requests';

  @override
  String get driverTabHistory => 'History';

  @override
  String get driverTabWallet => 'Wallet';

  @override
  String get driverTabProfile => 'Profile';

  @override
  String get driverSessionNotFound => 'Session not found';

  @override
  String get logoutConfirmDriver => 'Are you sure you want to log out?';

  @override
  String get gpsError => 'Unable to get position. Check GPS.';

  @override
  String get insufficientCredit => 'Insufficient credit';

  @override
  String get recharge => 'Recharge';

  @override
  String get driver => 'Driver';

  @override
  String get hello => 'Hello,';

  @override
  String get myEarnings => 'My earnings';

  @override
  String get loading => 'Loading...';

  @override
  String get onlineMode => 'Online mode';

  @override
  String get readyForRides => 'Ready to receive rides';

  @override
  String get offline => 'Offline';

  @override
  String get requestsNearby => 'Requests nearby';

  @override
  String get goOnlineToSeeRides => 'Go online to see nearby rides';

  @override
  String noRequestsInRadius(String km) {
    return 'No requests within $km km';
  }

  @override
  String get nearbyRequest => 'Nearby request';

  @override
  String requestsCount(int count) {
    return '$count request(s) nearby';
  }

  @override
  String get seeAll => 'See all';

  @override
  String get takeRide => 'Take ride';

  @override
  String get accepting => 'Accepting...';

  @override
  String get refuse => 'Refuse';

  @override
  String get accept => 'Accept';

  @override
  String get addressNotSpecified => 'Not specified';

  @override
  String get offlineMode => 'Offline mode';

  @override
  String get enableOnlineInHomeTab =>
      'Enable online mode in the Home tab to receive ride requests.';

  @override
  String get filtering => 'Filtering';

  @override
  String get searchRadius => 'Search radius';

  @override
  String get noNearbyRequests => 'No nearby requests';

  @override
  String requestsWillAppearHere(String km) {
    return 'Requests within $km km will appear here.';
  }

  @override
  String get noHistory => 'No rides in history';

  @override
  String get historyHint =>
      'Your completed and cancelled rides will appear here.';

  @override
  String get history => 'History';

  @override
  String get total => 'Total';

  @override
  String get completed => 'Completed';

  @override
  String get cancelled => 'Cancelled';

  @override
  String minBalanceRequired(String amount) {
    return 'Minimum balance required: $amount FCFA to receive rides and use the map.';
  }

  @override
  String rechargeMinAmount(String amount) {
    return 'Recharge at least $amount FCFA';
  }

  @override
  String get serviceSimple => 'Simple';

  @override
  String get serviceStandard => 'Standard';

  @override
  String get serviceVip => 'VIP';

  @override
  String get paymentCash => 'Cash';

  @override
  String get paymentWallet => 'Wallet';

  @override
  String get paymentNita => 'NITA';

  @override
  String get paymentAmana => 'AMANA';

  @override
  String get phoneNumber => 'Number';

  @override
  String get errorLabel => 'Error';
}
