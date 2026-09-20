import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Le SDK Google Maps iOS exige un appel explicite à provideAPIKey — la clé
    // GMSApiKey dans Info.plist seule ne suffit pas (voir doc officielle
    // google_maps_flutter / Maps SDK for iOS). On réutilise la même entrée
    // Info.plist pour ne pas dupliquer la clé une 4e fois dans le repo.
    if let apiKey = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String,
      !apiKey.isEmpty
    {
      GMSServices.provideAPIKey(apiKey)
    }

    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
