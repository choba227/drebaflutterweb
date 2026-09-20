import 'address_voice_platform.dart';
import 'address_voice_platform_stub.dart'
    if (dart.library.io) 'address_voice_platform_io.dart'
    if (dart.library.html) 'address_voice_platform_web.dart'
    if (dart.library.js_interop) 'address_voice_platform_web.dart';

AddressVoicePlatform createAddressVoicePlatform() =>
    createAddressVoicePlatformImpl();
