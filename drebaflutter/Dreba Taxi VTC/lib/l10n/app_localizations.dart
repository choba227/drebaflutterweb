import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_ha.dart';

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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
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
    Locale('ar'),
    Locale('en'),
    Locale('fr'),
    Locale('ha')
  ];

  /// No description provided for @appTitle.
  ///
  /// In fr, this message translates to:
  /// **'Taxi DREBA'**
  String get appTitle;

  /// No description provided for @settings.
  ///
  /// In fr, this message translates to:
  /// **'Paramètres'**
  String get settings;

  /// No description provided for @settingsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Paramètres'**
  String get settingsTitle;

  /// No description provided for @notifications.
  ///
  /// In fr, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @settingsSectionPreferences.
  ///
  /// In fr, this message translates to:
  /// **'Préférences'**
  String get settingsSectionPreferences;

  /// No description provided for @settingsEmailNotificationsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Notifications par email'**
  String get settingsEmailNotificationsTitle;

  /// No description provided for @settingsEmailNotificationsSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Recevoir des notifications sur vos réservations'**
  String get settingsEmailNotificationsSubtitle;

  /// No description provided for @settingsSmsNotificationsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Notifications SMS'**
  String get settingsSmsNotificationsTitle;

  /// No description provided for @settingsSmsNotificationsSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Recevoir des SMS pour les confirmations'**
  String get settingsSmsNotificationsSubtitle;

  /// No description provided for @settingsPushNotificationsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Notifications push'**
  String get settingsPushNotificationsTitle;

  /// No description provided for @settingsPushNotificationsSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Recevoir des notifications en temps réel'**
  String get settingsPushNotificationsSubtitle;

  /// No description provided for @settingsChooseLanguage.
  ///
  /// In fr, this message translates to:
  /// **'Choisir la langue'**
  String get settingsChooseLanguage;

  /// No description provided for @settingsChooseTheme.
  ///
  /// In fr, this message translates to:
  /// **'Choisir le thème'**
  String get settingsChooseTheme;

  /// No description provided for @language.
  ///
  /// In fr, this message translates to:
  /// **'Langue'**
  String get language;

  /// No description provided for @languageFrench.
  ///
  /// In fr, this message translates to:
  /// **'Français'**
  String get languageFrench;

  /// No description provided for @languageEnglish.
  ///
  /// In fr, this message translates to:
  /// **'Anglais'**
  String get languageEnglish;

  /// No description provided for @languageHausa.
  ///
  /// In fr, this message translates to:
  /// **'Haoussa'**
  String get languageHausa;

  /// No description provided for @languageArabic.
  ///
  /// In fr, this message translates to:
  /// **'Arabe'**
  String get languageArabic;

  /// No description provided for @theme.
  ///
  /// In fr, this message translates to:
  /// **'Thème'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In fr, this message translates to:
  /// **'Système'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In fr, this message translates to:
  /// **'Clair'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In fr, this message translates to:
  /// **'Sombre'**
  String get themeDark;

  /// No description provided for @logout.
  ///
  /// In fr, this message translates to:
  /// **'Déconnexion'**
  String get logout;

  /// No description provided for @back.
  ///
  /// In fr, this message translates to:
  /// **'Retour'**
  String get back;

  /// No description provided for @ok.
  ///
  /// In fr, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @cancel.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get cancel;

  /// No description provided for @settingsSectionRides.
  ///
  /// In fr, this message translates to:
  /// **'Prise de course'**
  String get settingsSectionRides;

  /// No description provided for @settingsRideSettings.
  ///
  /// In fr, this message translates to:
  /// **'Paramètres de prise de course'**
  String get settingsRideSettings;

  /// No description provided for @settingsRideSettingsSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Rayon, sons, vibration, navigation automatique'**
  String get settingsRideSettingsSubtitle;

  /// No description provided for @settingsSectionAccount.
  ///
  /// In fr, this message translates to:
  /// **'Compte'**
  String get settingsSectionAccount;

  /// No description provided for @settingsEditProfile.
  ///
  /// In fr, this message translates to:
  /// **'Modifier le profil'**
  String get settingsEditProfile;

  /// No description provided for @settingsEditProfileSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Gérer vos informations personnelles'**
  String get settingsEditProfileSubtitle;

  /// No description provided for @settingsChangePassword.
  ///
  /// In fr, this message translates to:
  /// **'Changer le mot de passe'**
  String get settingsChangePassword;

  /// No description provided for @settingsChangePin.
  ///
  /// In fr, this message translates to:
  /// **'Changer le code PIN'**
  String get settingsChangePin;

  /// No description provided for @settingsChangePasswordSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Mettre à jour votre mot de passe (compte email)'**
  String get settingsChangePasswordSubtitle;

  /// No description provided for @settingsChangePinSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Mettre à jour votre code PIN'**
  String get settingsChangePinSubtitle;

  /// No description provided for @settingsSectionSecurity.
  ///
  /// In fr, this message translates to:
  /// **'Sécurité'**
  String get settingsSectionSecurity;

  /// No description provided for @settingsMfaTitle.
  ///
  /// In fr, this message translates to:
  /// **'Double authentification (SMS)'**
  String get settingsMfaTitle;

  /// No description provided for @settingsMfaSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Code SMS en plus du mot de passe ou de la connexion'**
  String get settingsMfaSubtitle;

  /// No description provided for @settingsSectionHelp.
  ///
  /// In fr, this message translates to:
  /// **'Aide et Support'**
  String get settingsSectionHelp;

  /// No description provided for @settingsChatSupport.
  ///
  /// In fr, this message translates to:
  /// **'Chat support'**
  String get settingsChatSupport;

  /// No description provided for @settingsChatSupportSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Discutez avec notre équipe'**
  String get settingsChatSupportSubtitle;

  /// No description provided for @settingsContactUs.
  ///
  /// In fr, this message translates to:
  /// **'Nous contacter'**
  String get settingsContactUs;

  /// No description provided for @settingsContactUsSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Support client'**
  String get settingsContactUsSubtitle;

  /// No description provided for @logoutConfirmTitle.
  ///
  /// In fr, this message translates to:
  /// **'Déconnexion'**
  String get logoutConfirmTitle;

  /// No description provided for @logoutConfirmMessage.
  ///
  /// In fr, this message translates to:
  /// **'Êtes-vous sûr de vouloir vous déconnecter ?'**
  String get logoutConfirmMessage;

  /// No description provided for @logoutButton.
  ///
  /// In fr, this message translates to:
  /// **'Se déconnecter'**
  String get logoutButton;

  /// No description provided for @notificationsEnabledTitle.
  ///
  /// In fr, this message translates to:
  /// **'Notifications activées'**
  String get notificationsEnabledTitle;

  /// No description provided for @notificationsEnabledBody.
  ///
  /// In fr, this message translates to:
  /// **'Vous recevrez maintenant en temps réel les infos de vos courses Taxi DREBA.'**
  String get notificationsEnabledBody;

  /// No description provided for @mfaLoginRequired.
  ///
  /// In fr, this message translates to:
  /// **'Connectez-vous avec Google, email ou SMS pour activer la double authentification.'**
  String get mfaLoginRequired;

  /// No description provided for @mfaAlreadyEnabled.
  ///
  /// In fr, this message translates to:
  /// **'La double authentification (SMS) est déjà activée.'**
  String get mfaAlreadyEnabled;

  /// No description provided for @mfaDialogTitle.
  ///
  /// In fr, this message translates to:
  /// **'Double authentification (SMS)'**
  String get mfaDialogTitle;

  /// No description provided for @mfaPhoneHint.
  ///
  /// In fr, this message translates to:
  /// **'Entrez le numéro qui recevra le code de vérification (8 chiffres).'**
  String get mfaPhoneHint;

  /// No description provided for @mfaSendCode.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer le code'**
  String get mfaSendCode;

  /// No description provided for @mfaInvalidPhone.
  ///
  /// In fr, this message translates to:
  /// **'Numéro invalide (8 chiffres).'**
  String get mfaInvalidPhone;

  /// No description provided for @mfaEnabledSuccess.
  ///
  /// In fr, this message translates to:
  /// **'Double authentification (SMS) activée.'**
  String get mfaEnabledSuccess;

  /// No description provided for @changePasswordTitle.
  ///
  /// In fr, this message translates to:
  /// **'Changer le mot de passe'**
  String get changePasswordTitle;

  /// No description provided for @changePasswordHint.
  ///
  /// In fr, this message translates to:
  /// **'Saisissez votre mot de passe actuel puis le nouveau.'**
  String get changePasswordHint;

  /// No description provided for @currentPassword.
  ///
  /// In fr, this message translates to:
  /// **'Mot de passe actuel'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau mot de passe'**
  String get newPassword;

  /// No description provided for @confirmPassword.
  ///
  /// In fr, this message translates to:
  /// **'Confirmer le nouveau mot de passe'**
  String get confirmPassword;

  /// No description provided for @passwordMinLength.
  ///
  /// In fr, this message translates to:
  /// **'Le nouveau mot de passe doit avoir au moins 6 caractères.'**
  String get passwordMinLength;

  /// No description provided for @passwordMismatch.
  ///
  /// In fr, this message translates to:
  /// **'Les mots de passe ne correspondent pas.'**
  String get passwordMismatch;

  /// No description provided for @passwordChangeSuccess.
  ///
  /// In fr, this message translates to:
  /// **'Mot de passe modifié avec succès.'**
  String get passwordChangeSuccess;

  /// No description provided for @oldPin.
  ///
  /// In fr, this message translates to:
  /// **'Ancien code PIN'**
  String get oldPin;

  /// No description provided for @newPin.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau code PIN'**
  String get newPin;

  /// No description provided for @confirmPin.
  ///
  /// In fr, this message translates to:
  /// **'Confirmer le nouveau code PIN'**
  String get confirmPin;

  /// No description provided for @pinMismatch.
  ///
  /// In fr, this message translates to:
  /// **'Les codes PIN ne correspondent pas'**
  String get pinMismatch;

  /// No description provided for @pinMinLength.
  ///
  /// In fr, this message translates to:
  /// **'Le code PIN doit contenir au moins 4 chiffres'**
  String get pinMinLength;

  /// No description provided for @sessionNotFound.
  ///
  /// In fr, this message translates to:
  /// **'Session client introuvable. Veuillez vous reconnecter.'**
  String get sessionNotFound;

  /// No description provided for @accountNotFound.
  ///
  /// In fr, this message translates to:
  /// **'Compte introuvable.'**
  String get accountNotFound;

  /// No description provided for @oldPinIncorrect.
  ///
  /// In fr, this message translates to:
  /// **'Ancien code PIN incorrect.'**
  String get oldPinIncorrect;

  /// No description provided for @pinChangeSuccess.
  ///
  /// In fr, this message translates to:
  /// **'Code PIN modifié avec succès.'**
  String get pinChangeSuccess;

  /// No description provided for @change.
  ///
  /// In fr, this message translates to:
  /// **'Changer'**
  String get change;

  /// No description provided for @tabHome.
  ///
  /// In fr, this message translates to:
  /// **'Accueil'**
  String get tabHome;

  /// No description provided for @tabFavorites.
  ///
  /// In fr, this message translates to:
  /// **'Favoris'**
  String get tabFavorites;

  /// No description provided for @tabWallet.
  ///
  /// In fr, this message translates to:
  /// **'Portefeuille'**
  String get tabWallet;

  /// No description provided for @tabHistory.
  ///
  /// In fr, this message translates to:
  /// **'Historique'**
  String get tabHistory;

  /// No description provided for @tabObjects.
  ///
  /// In fr, this message translates to:
  /// **'Objets'**
  String get tabObjects;

  /// No description provided for @tabProfile.
  ///
  /// In fr, this message translates to:
  /// **'Profil'**
  String get tabProfile;

  /// No description provided for @myAccount.
  ///
  /// In fr, this message translates to:
  /// **'Mon Compte'**
  String get myAccount;

  /// No description provided for @sessionNotFoundShort.
  ///
  /// In fr, this message translates to:
  /// **'Session introuvable'**
  String get sessionNotFoundShort;

  /// No description provided for @reconnectToSeeBookings.
  ///
  /// In fr, this message translates to:
  /// **'Veuillez vous reconnecter pour voir vos réservations.'**
  String get reconnectToSeeBookings;

  /// No description provided for @signIn.
  ///
  /// In fr, this message translates to:
  /// **'Se connecter'**
  String get signIn;

  /// No description provided for @bookingCancelledPenalty.
  ///
  /// In fr, this message translates to:
  /// **'Réservation annulée. Pénalité de 100 FCFA appliquée.'**
  String get bookingCancelledPenalty;

  /// No description provided for @backToWaiting.
  ///
  /// In fr, this message translates to:
  /// **'Retour à l\'attente'**
  String get backToWaiting;

  /// No description provided for @followRide.
  ///
  /// In fr, this message translates to:
  /// **'Suivre la course'**
  String get followRide;

  /// No description provided for @forSomeone.
  ///
  /// In fr, this message translates to:
  /// **'Pour quelqu\'un'**
  String get forSomeone;

  /// No description provided for @statusPending.
  ///
  /// In fr, this message translates to:
  /// **'Attente'**
  String get statusPending;

  /// No description provided for @statusAccepted.
  ///
  /// In fr, this message translates to:
  /// **'Acceptée'**
  String get statusAccepted;

  /// No description provided for @statusInProgress.
  ///
  /// In fr, this message translates to:
  /// **'En cours'**
  String get statusInProgress;

  /// No description provided for @statusCompleted.
  ///
  /// In fr, this message translates to:
  /// **'Terminée'**
  String get statusCompleted;

  /// No description provided for @statusCancelled.
  ///
  /// In fr, this message translates to:
  /// **'Annulée'**
  String get statusCancelled;

  /// No description provided for @driverTabHome.
  ///
  /// In fr, this message translates to:
  /// **'Accueil'**
  String get driverTabHome;

  /// No description provided for @driverTabRequests.
  ///
  /// In fr, this message translates to:
  /// **'Demandes'**
  String get driverTabRequests;

  /// No description provided for @driverTabHistory.
  ///
  /// In fr, this message translates to:
  /// **'Historique'**
  String get driverTabHistory;

  /// No description provided for @driverTabWallet.
  ///
  /// In fr, this message translates to:
  /// **'Portefeuille'**
  String get driverTabWallet;

  /// No description provided for @driverTabProfile.
  ///
  /// In fr, this message translates to:
  /// **'Profil'**
  String get driverTabProfile;

  /// No description provided for @driverSessionNotFound.
  ///
  /// In fr, this message translates to:
  /// **'Session introuvable'**
  String get driverSessionNotFound;

  /// No description provided for @logoutConfirmDriver.
  ///
  /// In fr, this message translates to:
  /// **'Voulez-vous vraiment vous déconnecter ?'**
  String get logoutConfirmDriver;

  /// No description provided for @gpsError.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d\'obtenir la position. Vérifiez le GPS.'**
  String get gpsError;

  /// No description provided for @insufficientCredit.
  ///
  /// In fr, this message translates to:
  /// **'Crédit insuffisant'**
  String get insufficientCredit;

  /// No description provided for @recharge.
  ///
  /// In fr, this message translates to:
  /// **'Recharger'**
  String get recharge;

  /// No description provided for @driver.
  ///
  /// In fr, this message translates to:
  /// **'Chauffeur'**
  String get driver;

  /// No description provided for @hello.
  ///
  /// In fr, this message translates to:
  /// **'Bonjour,'**
  String get hello;

  /// No description provided for @myEarnings.
  ///
  /// In fr, this message translates to:
  /// **'Mes Recettes'**
  String get myEarnings;

  /// No description provided for @loading.
  ///
  /// In fr, this message translates to:
  /// **'Chargement...'**
  String get loading;

  /// No description provided for @onlineMode.
  ///
  /// In fr, this message translates to:
  /// **'Mode en ligne'**
  String get onlineMode;

  /// No description provided for @readyForRides.
  ///
  /// In fr, this message translates to:
  /// **'Prêt à recevoir des courses'**
  String get readyForRides;

  /// No description provided for @offline.
  ///
  /// In fr, this message translates to:
  /// **'Hors ligne'**
  String get offline;

  /// No description provided for @requestsNearby.
  ///
  /// In fr, this message translates to:
  /// **'Demandes à l\'alentour'**
  String get requestsNearby;

  /// No description provided for @goOnlineToSeeRides.
  ///
  /// In fr, this message translates to:
  /// **'Passez en mode en ligne pour voir les courses proches'**
  String get goOnlineToSeeRides;

  /// No description provided for @noRequestsInRadius.
  ///
  /// In fr, this message translates to:
  /// **'Aucune demande dans un rayon de {km} km'**
  String noRequestsInRadius(String km);

  /// No description provided for @nearbyRequest.
  ///
  /// In fr, this message translates to:
  /// **'Demande proche'**
  String get nearbyRequest;

  /// No description provided for @requestsCount.
  ///
  /// In fr, this message translates to:
  /// **'{count} demande(s) à l\'alentour'**
  String requestsCount(int count);

  /// No description provided for @seeAll.
  ///
  /// In fr, this message translates to:
  /// **'Voir tout'**
  String get seeAll;

  /// No description provided for @takeRide.
  ///
  /// In fr, this message translates to:
  /// **'Prendre la course'**
  String get takeRide;

  /// No description provided for @accepting.
  ///
  /// In fr, this message translates to:
  /// **'Acceptation...'**
  String get accepting;

  /// No description provided for @refuse.
  ///
  /// In fr, this message translates to:
  /// **'Refuser'**
  String get refuse;

  /// No description provided for @accept.
  ///
  /// In fr, this message translates to:
  /// **'Accepter'**
  String get accept;

  /// No description provided for @addressNotSpecified.
  ///
  /// In fr, this message translates to:
  /// **'Non précisée'**
  String get addressNotSpecified;

  /// No description provided for @offlineMode.
  ///
  /// In fr, this message translates to:
  /// **'Mode hors ligne'**
  String get offlineMode;

  /// No description provided for @enableOnlineInHomeTab.
  ///
  /// In fr, this message translates to:
  /// **'Activez le mode en ligne dans l\'onglet Accueil pour recevoir les demandes de course.'**
  String get enableOnlineInHomeTab;

  /// No description provided for @filtering.
  ///
  /// In fr, this message translates to:
  /// **'Filtrage'**
  String get filtering;

  /// No description provided for @searchRadius.
  ///
  /// In fr, this message translates to:
  /// **'Rayon de recherche'**
  String get searchRadius;

  /// No description provided for @noNearbyRequests.
  ///
  /// In fr, this message translates to:
  /// **'Aucune demande proche'**
  String get noNearbyRequests;

  /// No description provided for @requestsWillAppearHere.
  ///
  /// In fr, this message translates to:
  /// **'Les demandes dans un rayon de {km} km apparaîtront ici.'**
  String requestsWillAppearHere(String km);

  /// No description provided for @noHistory.
  ///
  /// In fr, this message translates to:
  /// **'Aucune course dans l\'historique'**
  String get noHistory;

  /// No description provided for @historyHint.
  ///
  /// In fr, this message translates to:
  /// **'Vos courses terminées et annulées apparaîtront ici.'**
  String get historyHint;

  /// No description provided for @history.
  ///
  /// In fr, this message translates to:
  /// **'Historique'**
  String get history;

  /// No description provided for @total.
  ///
  /// In fr, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @completed.
  ///
  /// In fr, this message translates to:
  /// **'Terminées'**
  String get completed;

  /// No description provided for @cancelled.
  ///
  /// In fr, this message translates to:
  /// **'Annulées'**
  String get cancelled;

  /// No description provided for @minBalanceRequired.
  ///
  /// In fr, this message translates to:
  /// **'Solde minimum requis : {amount} FCFA pour recevoir des courses et utiliser la carte.'**
  String minBalanceRequired(String amount);

  /// No description provided for @rechargeMinAmount.
  ///
  /// In fr, this message translates to:
  /// **'Rechargez au moins {amount} FCFA'**
  String rechargeMinAmount(String amount);

  /// No description provided for @serviceSimple.
  ///
  /// In fr, this message translates to:
  /// **'Simple'**
  String get serviceSimple;

  /// No description provided for @serviceStandard.
  ///
  /// In fr, this message translates to:
  /// **'Standard'**
  String get serviceStandard;

  /// No description provided for @serviceVip.
  ///
  /// In fr, this message translates to:
  /// **'VIP'**
  String get serviceVip;

  /// No description provided for @paymentCash.
  ///
  /// In fr, this message translates to:
  /// **'Espèces'**
  String get paymentCash;

  /// No description provided for @paymentWallet.
  ///
  /// In fr, this message translates to:
  /// **'Wallet'**
  String get paymentWallet;

  /// No description provided for @paymentNita.
  ///
  /// In fr, this message translates to:
  /// **'NITA'**
  String get paymentNita;

  /// No description provided for @paymentAmana.
  ///
  /// In fr, this message translates to:
  /// **'AMANA'**
  String get paymentAmana;

  /// No description provided for @phoneNumber.
  ///
  /// In fr, this message translates to:
  /// **'Numéro'**
  String get phoneNumber;

  /// No description provided for @errorLabel.
  ///
  /// In fr, this message translates to:
  /// **'Erreur'**
  String get errorLabel;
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
      <String>['ar', 'en', 'fr', 'ha'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
    case 'ha':
      return AppLocalizationsHa();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
