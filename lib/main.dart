import 'dart:math' as math;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appController.restore();
  runApp(const CulNearApp());
}

enum LocationMode { live, demoSultanahmet }

class GeoCoordinate {
  const GeoCoordinate({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  String get formattedTr =>
      '${latitude.toStringAsFixed(4)}° K, ${longitude.toStringAsFixed(4)}° D';

  String get formattedEn =>
      '${latitude.toStringAsFixed(4)}° N, ${longitude.toStringAsFixed(4)}° E';
}

class LocationSnapshot {
  const LocationSnapshot({
    required this.coordinate,
    required this.labelTr,
    required this.labelEn,
  });

  final GeoCoordinate coordinate;
  final String labelTr;
  final String labelEn;

  String label(bool isEn) => isEn ? labelEn : labelTr;
}

class HistoryDiscoveryEntry {
  const HistoryDiscoveryEntry({
    required this.placeId,
    required this.visitedAtLabelTr,
    required this.visitedAtLabelEn,
    required this.mode,
  });

  final String placeId;
  final String visitedAtLabelTr;
  final String visitedAtLabelEn;
  final LocationMode mode;

  String visitedAtLabel(bool isEn) => isEn ? visitedAtLabelEn : visitedAtLabelTr;
}

class ChatMessageItem {
  const ChatMessageItem({
    required this.text,
    required this.isUser,
    this.recommendedPlace,
    this.routeSummary,
  });

  final String text;
  final bool isUser;
  final CulturalPlace? recommendedPlace;
  final String? routeSummary;
}

/// İki koordinat arası kuş uçuşu mesafe (metre)
int calculateDistanceMeters(GeoCoordinate a, GeoCoordinate b) {
  const earthRadiusMeters = 6371000.0;
  final dLat = _degToRad(b.latitude - a.latitude);
  final dLon = _degToRad(b.longitude - a.longitude);
  final lat1 = _degToRad(a.latitude);
  final lat2 = _degToRad(b.latitude);

  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLon / 2) * math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return (earthRadiusMeters * c).round();
}

double _degToRad(double deg) => deg * (math.pi / 180.0);

int estimateWalkMinutes(int distanceMeters) {
  final mins = (distanceMeters / 75.0).ceil();
  return mins < 1 ? 1 : mins;
}

int estimateDriveMinutes(int distanceMeters) {
  final mins = (distanceMeters / 350.0).ceil() + 3;
  return mins < 2 ? 2 : mins;
}

/// Uygulama genelinde ortak dil, oturum, konum modu, izin/güvenlik ve kaydedilenler durumu
class CulNearController extends ChangeNotifier {
  String languageCode = 'tr'; // 'tr' veya 'en'
  String userName = 'Nur';
  String userEmail = 'nur@culnear.app';
  bool isEmailVerified = false;
  bool isAuthenticated = false;

  // Birbirinden ayrı Demo ve Canlı Konum state'leri
  LocationMode locationMode = LocationMode.live;

  final LocationSnapshot demoSultanahmetState = const LocationSnapshot(
    coordinate: GeoCoordinate(latitude: 41.0054, longitude: 28.9768),
    labelTr: 'Sultanahmet, Fatih / İstanbul',
    labelEn: 'Sultanahmet, Fatih / Istanbul',
  );

  // Aktif canlı konum state'i (yenilemede başka semte atlamaz)
  LocationSnapshot liveLocationState = const LocationSnapshot(
    coordinate: GeoCoordinate(latitude: 41.0846, longitude: 28.9721),
    labelTr: 'Kağıthane / İstanbul',
    labelEn: 'Kağıthane / Istanbul',
  );

  GeoCoordinate get activeCoordinate => locationMode == LocationMode.live
      ? liveLocationState.coordinate
      : demoSultanahmetState.coordinate;

  String currentLocationDisplay(bool isEn) => locationMode == LocationMode.live
      ? liveLocationState.label(isEn)
      : demoSultanahmetState.label(isEn);

  String currentCoordinatesDisplay(bool isEn) =>
      isEn ? activeCoordinate.formattedEn : activeCoordinate.formattedTr;

  int distanceForPlace(CulturalPlace place) {
    return calculateDistanceMeters(activeCoordinate, place.coordinate);
  }

  int walkMinutesForPlace(CulturalPlace place) {
    return estimateWalkMinutes(distanceForPlace(place));
  }

  int driveMinutesForPlace(CulturalPlace place) {
    return estimateDriveMinutes(distanceForPlace(place));
  }

  // Bildirim & Keşif Tercihleri
  bool culturalNotifications = true;
  bool locationTracking = true;
  bool quietHours = true;
  String notificationFrequency = 'Dengeli';
  int notificationRadiusMeters = 500;
  String waitDuration = '1 saat';
  bool isWalking = true;
  int walkMaxMinutes = 15;
  int driveMaxMinutes = 15;

  // Gizlilik ve İzinler
  bool locationPermissionGranted = true;
  bool notificationPermissionGranted = true;
  String locationDataUsage = 'Yakınlık ve süre filtreleme';

  int get activeMaxMinutes => isWalking ? walkMaxMinutes : driveMaxMinutes;

  final Set<String> _savedIds = {'yerebatan', 'ayasofya'};
  final List<HistoryDiscoveryEntry> _historyEntries = [
    const HistoryDiscoveryEntry(
      placeId: 'yerebatan',
      visitedAtLabelTr: 'Bugün, 14:20',
      visitedAtLabelEn: 'Today, 2:20 PM',
      mode: LocationMode.demoSultanahmet,
    ),
    const HistoryDiscoveryEntry(
      placeId: 'topkapi_sarayi',
      visitedAtLabelTr: 'Dün, 16:45',
      visitedAtLabelEn: 'Yesterday, 4:45 PM',
      mode: LocationMode.demoSultanahmet,
    ),
  ];

  Set<String> get savedIds => Set.unmodifiable(_savedIds);
  List<HistoryDiscoveryEntry> get historyEntries =>
      List.unmodifiable(_historyEntries);

  SharedPreferences? _prefs;

  Future<void> restore() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString('culnear_state_v1');
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      languageCode = data['languageCode'] as String? ?? languageCode;
      userName = data['userName'] as String? ?? userName;
      userEmail = data['userEmail'] as String? ?? userEmail;
      isEmailVerified = data['isEmailVerified'] as bool? ?? isEmailVerified;
      isAuthenticated = data['isAuthenticated'] as bool? ?? isAuthenticated;
      culturalNotifications = data['culturalNotifications'] as bool? ?? culturalNotifications;
      locationTracking = data['locationTracking'] as bool? ?? locationTracking;
      quietHours = data['quietHours'] as bool? ?? quietHours;
      notificationFrequency = data['notificationFrequency'] as String? ?? notificationFrequency;
      notificationRadiusMeters = data['notificationRadiusMeters'] as int? ?? notificationRadiusMeters;
      waitDuration = data['waitDuration'] as String? ?? waitDuration;
      isWalking = data['isWalking'] as bool? ?? isWalking;
      walkMaxMinutes = data['walkMaxMinutes'] as int? ?? walkMaxMinutes;
      driveMaxMinutes = data['driveMaxMinutes'] as int? ?? driveMaxMinutes;
      locationPermissionGranted = data['locationPermissionGranted'] as bool? ?? locationPermissionGranted;
      notificationPermissionGranted = data['notificationPermissionGranted'] as bool? ?? notificationPermissionGranted;
      locationDataUsage = data['locationDataUsage'] as String? ?? locationDataUsage;
      locationMode = data['locationMode'] == 'demoSultanahmet'
          ? LocationMode.demoSultanahmet : LocationMode.live;
      final saved = data['savedIds'];
      if (saved is List) {
        _savedIds..clear()..addAll(saved.whereType<String>());
      }
      final history = data['history'];
      if (history is List) {
        _historyEntries..clear()..addAll(history.map((e) => HistoryDiscoveryEntry(
          placeId: e['placeId'] as String,
          visitedAtLabelTr: e['tr'] as String,
          visitedAtLabelEn: e['en'] as String,
          mode: e['mode'] == 'demoSultanahmet' ? LocationMode.demoSultanahmet : LocationMode.live,
        )));
      }
    } catch (e) {
      debugPrint('CulNear restore: $e');
    }
  }

  Future<void> _persist() async {
    try {
      await _prefs?.setString('culnear_state_v1', jsonEncode({
        'languageCode': languageCode,
        'userName': userName,
        'userEmail': userEmail,
        'isEmailVerified': isEmailVerified,
        'isAuthenticated': isAuthenticated,
        'culturalNotifications': culturalNotifications,
        'locationTracking': locationTracking,
        'quietHours': quietHours,
        'notificationFrequency': notificationFrequency,
        'notificationRadiusMeters': notificationRadiusMeters,
        'waitDuration': waitDuration,
        'isWalking': isWalking,
        'walkMaxMinutes': walkMaxMinutes,
        'driveMaxMinutes': driveMaxMinutes,
        'locationPermissionGranted': locationPermissionGranted,
        'notificationPermissionGranted': notificationPermissionGranted,
        'locationDataUsage': locationDataUsage,
        'locationMode': locationMode.name,
        'savedIds': _savedIds.toList(),
        'history': _historyEntries.map((e) => {
          'placeId': e.placeId, 'tr': e.visitedAtLabelTr,
          'en': e.visitedAtLabelEn, 'mode': e.mode.name,
        }).toList(),
      }));
    } catch (e) {
      debugPrint('CulNear save: $e');
    }
  }

  @override
  void notifyListeners() {
    _persist();
    super.notifyListeners();
  }

  void setLanguage(String code) {
    if (code != 'tr' && code != 'en') return;
    if (languageCode == code) return;
    languageCode = code;
    notifyListeners();
  }

  bool isSaved(String placeId) => _savedIds.contains(placeId);

  void toggleSaved(String placeId) {
    if (_savedIds.contains(placeId)) {
      _savedIds.remove(placeId);
    } else {
      _savedIds.add(placeId);
    }
    notifyListeners();
  }

  void recordVisited(String placeId) {
    _historyEntries.removeWhere((e) => e.placeId == placeId);
    _historyEntries.insert(
      0,
      HistoryDiscoveryEntry(
        placeId: placeId,
        visitedAtLabelTr: 'Az önce incelendi',
        visitedAtLabelEn: 'Viewed just now',
        mode: locationMode,
      ),
    );
    notifyListeners();
  }

  void clearHistory() {
    _historyEntries.clear();
    notifyListeners();
  }

  void selectLiveLocation() {
    locationMode = LocationMode.live;
    if (!locationPermissionGranted) {
      locationPermissionGranted = true;
      locationTracking = true;
    }
    liveLocationState = LocationSnapshot(
      coordinate: GeoCoordinate(
        latitude: liveLocationState.coordinate.latitude,
        longitude: liveLocationState.coordinate.longitude,
      ),
      labelTr: liveLocationState.labelTr,
      labelEn: liveLocationState.labelEn,
    );
    notifyListeners();
  }

  void refreshLiveLocation() {
    locationMode = LocationMode.live;
    locationPermissionGranted = true;
    locationTracking = true;
    liveLocationState = LocationSnapshot(
      coordinate: GeoCoordinate(
        latitude: liveLocationState.coordinate.latitude,
        longitude: liveLocationState.coordinate.longitude,
      ),
      labelTr: liveLocationState.labelTr,
      labelEn: liveLocationState.labelEn,
    );
    notifyListeners();
  }

  void updateLiveLocationSnapshot(LocationSnapshot snapshot) {
    liveLocationState = snapshot;
    locationMode = LocationMode.live;
    locationPermissionGranted = true;
    locationTracking = true;
    notifyListeners();
  }

  void selectDemoSultanahmetLocation() {
    locationMode = LocationMode.demoSultanahmet;
    notifyListeners();
  }

  void signInSession({required String emailOrName}) {
    final trimmed = emailOrName.trim();
    if (trimmed.isNotEmpty) {
      if (trimmed.contains('@')) {
        userEmail = trimmed;
        final prefix = trimmed.split('@').first;
        userName = prefix.isEmpty
            ? userName
            : prefix[0].toUpperCase() + prefix.substring(1);
      } else {
        userName = trimmed.split(' ').first;
      }
    }
    isAuthenticated = true;
    notifyListeners();
  }

  void registerSession({required String fullName, required String email}) {
    final cleanName = fullName.trim();
    userName = cleanName.isEmpty ? 'Nur' : cleanName.split(' ').first;
    if (email.trim().isNotEmpty) {
      userEmail = email.trim();
    }
    isEmailVerified = false;
    isAuthenticated = true;
    notifyListeners();
  }

  void signOutSession() {
    isAuthenticated = false;
    notifyListeners();
  }

  void deleteAccountSession() {
    _savedIds.clear();
    _historyEntries.clear();
    isAuthenticated = false;
    isEmailVerified = false;
    userEmail = 'nur@culnear.app';
    userName = 'Nur';
    notifyListeners();
  }

  void updatePref(VoidCallback updater) {
    updater();
    notifyListeners();
  }
}

final CulNearController appController = CulNearController();

/// İki dilli metin sözlüğü (Türkçe & English)
class AppStrings {
  AppStrings(this.lang);

  final String lang;
  bool get isEn => lang == 'en';

  String get appName => 'CulNear';
  String get tagline =>
      isEn ? 'Culture right beside you.' : 'Kültür, yanı başında.';

  // Giriş & Kayıt & Şifremi Unuttum
  String get welcomeBackTitle =>
      isEn ? 'Welcome Back!' : 'Yeniden hoş geldin!';
  String get welcomeBackSubtitle => isEn
      ? 'New stories are waiting to be discovered. Log in to pick up where you left off.'
      : 'Keşfedilecek yeni hikâyeler seni bekliyor. Kaldığın yerden devam etmek için giriş yap.';
  String get emailOrPhoneHint =>
      isEn ? 'Email or phone number' : 'E-posta veya telefon numarası';
  String get passwordHint => isEn ? 'Password' : 'Şifre';
  String get confirmPasswordHint =>
      isEn ? 'Confirm Password' : 'Şifre Tekrar';
  String get forgotPassword =>
      isEn ? 'Forgot Password?' : 'Şifremi Unuttum?';
  String get forgotPasswordTitle =>
      isEn ? 'Reset Your Password' : 'Şifre Sıfırlama';
  String get forgotPasswordDesc => isEn
      ? 'Enter your email address and we will send a password reset link.'
      : 'E-posta adresini gir, şifre sıfırlama bağlantısı gönderelim.';
  String get sendResetLink =>
      isEn ? 'Send Reset Link' : 'Sıfırlama Bağlantısı Gönder';
  String resetSentMsg(String email) => isEn
      ? 'Password reset link sent to $email.'
      : '$email adresine şifre sıfırlama bağlantısı gönderildi.';
  String get logIn => isEn ? 'Log In' : 'Giriş Yap';
  String get signUp => isEn ? 'Sign Up' : 'Kayıt Ol';
  String get noAccountPrompt =>
      isEn ? "Don't have an account? " : 'Hesabınız yok mu? ';
  String get haveAccountPrompt =>
      isEn ? 'Already have an account? ' : 'Zaten hesabınız var mı? ';
  String get joinUsSubtitle =>
      isEn ? 'Join us on the journey.' : 'Hadi aramıza katılın.';
  String get fullNameHint => isEn ? 'Full Name' : 'Ad Soyad';
  String get emailHint => isEn ? 'Your email address' : 'E-posta adresiniz';
  String get phoneHint => isEn ? 'Your phone number' : 'Telefon numaranız';
  String get termsText => isEn
      ? 'I have read and accept the terms of use and privacy policy.'
      : 'Kullanım koşullarını ve gizlilik politikasını okudum, kabul ediyorum.';

  // Keşif Tercihleri
  String get onboardingTitle => isEn
      ? 'Let’s tailor your discovery experience.'
      : 'Keşif deneyimini sana özel hale getirelim.';
  String get culturalNotifTitle => isEn
      ? 'Cultural discovery notifications'
      : 'Kültürel keşif bildirimleri';
  String get culturalNotifSub => isEn
      ? 'Get suggestions for nearby cultural spots.'
      : 'Yakınındaki kültürel noktalar için öneri al.';
  String get locationTrackingTitle =>
      isEn ? 'Location tracking' : 'Konum takibi';
  String get locationTrackingSub => isEn
      ? 'Offer discovery ideas based on your area.'
      : 'Bulunduğun bölgeye göre keşif önerileri sun.';
  String get quietHoursTitle =>
      isEn ? 'Quiet hours (22.00–09.00)' : 'Sessiz saatler (22.00–09.00)';
  String get quietHoursSub => isEn
      ? 'Do not send notifications at night.'
      : 'Gece saatlerinde bildirim gönderme.';
  String get proximityQuestion => isEn
      ? 'How close to a cultural spot would you like to be notified?'
      : 'Kültürel bir noktaya ne kadar yaklaştığında haberdar olmak istersin?';
  String get notifFrequencyLabel =>
      isEn ? 'Notification frequency' : 'Bildirim sıklığı';
  String get freqCalm => isEn ? 'Calm' : 'Sakin';
  String get freqBalanced => isEn ? 'Balanced' : 'Dengeli';
  String get freqActive => isEn ? 'Active' : 'Aktif';
  String get dwellTimeQuestion => isEn
      ? 'When spending time in an area, when do you want discovery suggestions?'
      : 'Bir bölgede vakit geçirirken ne zaman keşif önerisi almak istersin?';
  String get discoveryDistanceLabel =>
      isEn ? 'Discovery distance' : 'Keşif mesafesi';
  String get walkingLabel => isEn ? 'Walking' : 'Yürüyerek';
  String get drivingLabel => isEn ? 'Driving' : 'Arabayla';
  String get startExploring => isEn ? 'Start Exploring' : 'Keşfe Başla';
  String get skipForNow => isEn ? 'Skip for Now' : 'Şimdilik Geç';

  // Alt Menü
  String get tabHome => isEn ? 'Home' : 'Ana Sayfa';
  String get tabExplore => isEn ? 'Explore' : 'Keşfet';
  String get tabSaved => isEn ? 'Saved Places' : 'Kaydedilenler';
  String get tabProfile => isEn ? 'Profile' : 'Profil';

  // Ana Sayfa & Konum Modu
  String greeting(String name) => isEn ? 'Hello $name!' : 'Merhaba $name!';
  String get homeSubtitle => isEn
      ? 'How about discovering a new story today?'
      : 'Bugün yeni bir hikâye keşfetmeye ne dersin?';
  String get searchHint => isEn
      ? 'Search a place, museum, or historic site…'
      : 'Bir yer, müze veya tarihi yapı ara…';
  String get searchResultsTitle => isEn ? 'Search Results' : 'Arama Sonuçları';
  String get noSearchResults => isEn
      ? 'No matching cultural places found in Istanbul.'
      : 'İstanbul genelinde aramana uygun kültürel yer bulunamadı.';
  String get currentLocationLabel =>
      isEn ? 'Your current location' : 'Şu anki konumun';
  String get demoMenuButtonLabel => 'Demo';
  String get liveLocationModeLabel =>
      isEn ? 'Live Location' : 'Canlı Konum';
  String get demoSultanahmetModeLabel =>
      isEn ? 'Demo Location: Sultanahmet' : 'Demo Konumu: Sultanahmet';
  String get refreshLiveLabel =>
      isEn ? 'Refresh GPS' : 'Canlı Konumu Yenile';
  String get nearbyDiscoveriesTitle =>
      isEn ? 'Discover Nearby' : 'Yakınındaki Keşifler';
  String get nearbyDiscoveriesSub => isEn
      ? 'History and culture are just a few steps away.'
      : 'Tarih ve kültür birkaç adım ötende.';
  String get editLabel => isEn ? 'Edit' : 'Düzenle';
  String get editDiscoveryDialogTitle => isEn
      ? 'Edit Discovery Distance & Mode'
      : 'Keşif Mesafesi ve Süresini Düzenle';
  String get applyLabel => isEn ? 'Apply' : 'Uygula';
  String get seeAll => isEn ? 'See All' : 'Tümünü Gör';
  String minutesLabel(int mins) => isEn ? '$mins min' : '$mins dk';
  String metersLabel(int m) => m >= 1000
      ? (isEn
          ? '${(m / 1000).toStringAsFixed(1)} km'
          : '${(m / 1000).toStringAsFixed(1)} km')
      : '$m m';
  String walkEta(int mins) => isEn ? '$mins min walk' : '$mins dk yürüme';
  String driveEta(int mins) => isEn ? '$mins min drive' : '$mins dk araç';

  // Genel keşif kartlarında mesafeye uygun tahmini ulaşım türü.
  String travelEta(CulturalPlace place, {bool respectPreference = false}) {
    final walk = appController.walkMinutesForPlace(place);
    final drive = appController.driveMinutesForPlace(place);
    if (!place.canWalk && !place.canDrive) {
      return isEn ? 'Boat access required' : 'Deniz ulaşımı gerekli';
    }
    final useWalk = place.canWalk &&
        (!place.canDrive || (walk <= 20 &&
            (!respectPreference || appController.isWalking)));
    final eta = useWalk ? walkEta(walk) : driveEta(drive);
    return isEn ? 'Est. $eta' : 'Tahmini $eta';
  }

  String get noNearbyInDuration => isEn
      ? 'No registered cultural spots found near your location.'
      : 'Yakınında kayıtlı kültürel nokta bulunamadı.';
  String get todayDiscoveryBadge =>
      isEn ? "Today's Discovery" : 'Bugünün Keşfi';
  String get inspectDiscovery => isEn ? 'Inspect Discovery' : 'Keşfi İncele';

  // Keşfet Sayfası & CulNear Kültür Asistanı
  String get exploreHeaderTitle =>
      isEn ? 'Explore Istanbul' : "İstanbul'u Keşfet";
  String get exploreHeaderSubtitle => isEn
      ? 'A new story awaits you on every corner.'
      : 'Her köşede yeni bir hikâye seni bekliyor.';
  String get exploreSearchHint => isEn
      ? 'Search museum, palace, historic place, or district...'
      : 'Müze, saray, tarihi yer veya semt ara...';
  String get aiAssistantTitle =>
      isEn ? 'CulNear Culture Assistant' : 'CulNear Kültür Asistanı';
  String get aiAssistantSubtitle => isEn
      ? 'Write your time, interest, or desired atmosphere; I’ll suggest a discovery for you.'
      : 'Süreni, ilgi alanını veya istediğin atmosferi yaz; sana uygun bir keşif önereyim.';
  String get aiChatInputHint => isEn
      ? 'Type a message or ask for a spot...'
      : 'Bir mesaj yaz veya keşif iste...';
  String get aiWelcomeMsg => isEn
      ? 'Hello! Tell me how much time you have, what interests you, or the atmosphere you’re looking for.'
      : 'Merhaba! Ne kadar vaktin olduğunu, ilgi alanını veya istediğin atmosferi yazabilirsin.';
  String get aiInspectPlace => isEn ? 'Inspect Place' : 'Yeri İncele';
  String get popularStopsTitle =>
      isEn ? 'Popular Cultural Stops' : 'Popüler Kültürel Duraklar';
  String get noExploreResults => isEn
      ? 'No cultural places match your search or category filter.'
      : 'Aramana veya seçili kategoriye uygun kültürel mekân bulunamadı.';

  // Kategoriler
  String categoryLabel(String key) {
    switch (key) {
      case 'all':
        return isEn ? 'All' : 'Tümü';
      case 'museums':
        return isEn ? 'Museums' : 'Müzeler';
      case 'palaces':
        return isEn ? 'Palaces' : 'Saraylar';
      case 'historic':
        return isEn ? 'Historic Sites' : 'Tarihi Yapılar';
      case 'heritage':
        return isEn ? 'Faith Heritage' : 'İnanç Mirası';
      case 'art':
        return isEn ? 'Art' : 'Sanat';
      case 'nature':
        return isEn ? 'Nature' : 'Doğa';
      default:
        return key;
    }
  }

  // Detay Sayfası & Bilet Yönlendirme
  String get getDirections => isEn ? 'Get Directions' : 'Yol Tarifi Al';
  String get ticketLinkLabel =>
      isEn ? 'Buy Tickets / View Ticket Page' : 'Bilet İçin Bakınız / Bilet Al';
  String get ticketSubtitle => isEn
      ? 'Official ticket & visiting info portal'
      : 'Resmî bilet ve ziyaret bilgilendirme sayfasına yönlendir';
  String ticketSheetTitle(String placeName) =>
      isEn ? 'Tickets — $placeName' : 'Bilet Yönlendirmesi — $placeName';
  String ticketSheetDesc(String placeName) => isEn
      ? 'You can check current visitor hours, MuseumPass validity, and online ticket availability for $placeName on the official ticket portal.'
      : '$placeName için güncel ziyaret saatlerini, MüzeKart geçerliliğini ve online bilet durumunu bilet sayfası üzerinden inceleyebilirsin.';
  String get openTicketPageBtn =>
      isEn ? 'Go to Ticket Page' : 'Bilet Sayfasına Git';
  String ticketOpenedMsg(String placeName) => isEn
      ? 'Opening ticket information for $placeName.'
      : '$placeName bilet bilgilendirme ekranı açıldı.';
  String get saveLabel => isEn ? 'Save' : 'Kaydet';
  String get savedLabel => isEn ? 'Saved' : 'Kaydedildi';
  String savedToast(String name) => isEn
      ? '$name added to Saved Places.'
      : '$name kaydedilenlere eklendi.';
  String unsavedToast(String name) => isEn
      ? '$name removed from Saved Places.'
      : '$name kaydedilenlerden çıkarıldı.';
  String directionsMsg(String name, String eta) => isEn
      ? 'Travel estimate for $name: $eta.'
      : '$name için ulaşım bilgisi: $eta.';

  // Kaydedilenler
  String get savedSubtitle => isEn
      ? 'Cultural spots you want to visit later.'
      : 'Daha sonra ziyaret etmek istediğin kültürel noktalar.';
  String savedCountText(int count) =>
      isEn ? '$count places saved' : '$count yer kaydedildi';
  String get noSavedEmpty => isEn
      ? 'No saved cultural spots yet. Tap the bookmark icon on any card to save it.'
      : 'Henüz kaydedilmiş bir kültürel mekân yok. Kartlardaki simgeye basarak ekleyebilirsin.';

  // Bildirimler
  String get notificationsTitle => isEn ? 'Notifications' : 'Bildirimler';

  // Profil, Geçmiş Keşifler & Ayarlar
  String get historySectionTitle => isEn
      ? 'Saved & Recent Discoveries'
      : 'Kaydedilenler & Geçmiş Keşifler';
  String get historySectionSub => isEn
      ? 'Quickly revisit spots you saved or recently viewed.'
      : 'Kaydettiğin veya son incelediğin kültür duraklarına hızlıca dön.';
  String get noHistoryEmpty => isEn
      ? 'No recently viewed discoveries yet. Open any cultural place to log it here.'
      : 'Henüz geçmiş keşif kaydı yok. Bir kültür noktasına girdiğinde burada görünür.';
  String get clearHistoryLabel => isEn ? 'Clear History' : 'Geçmişi Temizle';

  String get settingsTitle => isEn ? 'Settings' : 'Ayarlar';
  String get settingsSubtitle => isEn
      ? 'Manage discovery, notifications, security, privacy, and language.'
      : 'Keşif, bildirim, güvenlik, gizlilik ve dil tercihlerini yönet.';
  String get notificationSettingsSection => isEn
      ? 'Notification & Location Preferences'
      : 'Bildirim ve Konum Tercihleri';
  String get accountSecuritySection =>
      isEn ? 'Account & Security' : 'Hesap ve Güvenlik';
  String get changePasswordTitle =>
      isEn ? 'Change Password' : 'Şifre Değiştir';
  String get changePasswordSub => isEn
      ? 'Update your account password securely.'
      : 'Hesap şifreni güvenli şekilde güncelle.';
  String get emailVerificationTitle =>
      isEn ? 'Email Verification' : 'E-posta Doğrulama';
  String emailVerificationSub(bool verified) => verified
      ? (isEn
          ? 'Your email address is verified.'
          : 'E-posta adresin doğrulandı.')
      : (isEn
          ? 'Email not verified yet. Send verification link.'
          : 'E-posta henüz doğrulanmadı. Doğrulama bağlantısı gönder.');
  String get verifiedBadge => isEn ? 'Verified' : 'Doğrulandı';
  String get verifyNowBadge => isEn ? 'Verify' : 'Doğrula';
  String get deleteAccountTitle => isEn ? 'Delete Account' : 'Hesabı Sil';
  String get deleteAccountSub => isEn
      ? 'Permanently remove your profile, saved places, and preferences.'
      : 'Profilini, kaydedilen yerlerini ve tercihlerini kalıcı olarak sil.';
  String get deleteAccountConfirmTitle =>
      isEn ? 'Delete Your Account?' : 'Hesabın Silinsin mi?';
  String get deleteAccountConfirmMsg => isEn
      ? 'This action will clear your saved places, discovery history, and account session.'
      : 'Bu işlem kaydedilen yerlerini, keşif geçmişini ve oturumunu temizleyecektir.';
  String get cancelLabel => isEn ? 'Cancel' : 'Vazgeç';
  String get deleteConfirmLabel => isEn ? 'Delete' : 'Hesabı Sil';

  String get privacyPermissionsSection =>
      isEn ? 'Privacy & Permissions' : 'Gizlilik ve İzinler';
  String get locationPermissionTitle =>
      isEn ? 'Location Permission' : 'Konum İzni';
  String get locationPermissionSub => isEn
      ? 'Allow access to live or demo area context for nearby spots.'
      : 'Yakındaki duraklar için konum erişimine izin ver.';
  String get notificationPermissionTitle =>
      isEn ? 'Notification Permission' : 'Bildirim İzni';
  String get notificationPermissionSub => isEn
      ? 'Allow cultural proximity and dwell-time alerts.'
      : 'Kültürel yakınlık ve bekleme süresi uyarılarına izin ver.';
  String get locationDataUsageTitle =>
      isEn ? 'Location Data Usage' : 'Konum Verisinin Kullanımı';
  String get locationDataUsageSub => isEn
      ? 'Used only to calculate distance and walking/driving duration.'
      : 'Yalnızca mesafe ve yürüme/araç süresini hesaplamak için kullanılır.';
  String get privacyPolicyTitle =>
      isEn ? 'Privacy Policy' : 'Gizlilik Politikası';
  String get privacyPolicySub => isEn
      ? 'Read how CulNear handles location and account data.'
      : 'CulNear’ın konum ve hesap verilerini nasıl işlediğini incele.';

  String get languageLabel => isEn ? 'Language' : 'Dil Seçeneği';
  String get logOut => isEn ? 'Log Out' : 'Çıkış Yap';
}

/// Kahve, bej ve krem renk paleti
class AppColors {
  static const background = Color(0xFFF6EFE6);
  static const cardFill = Color(0xFFFCF8F2);
  static const softFill = Color(0xFFF1E6D8);
  static const primaryBrown = Color(0xFF7B4B2A);
  static const darkBrown = Color(0xFF4A2E1B);
  static const savedBlack = Color(0xFF1A1412);
  static const mutedBrown = Color(0xFF8E735B);
  static const borderBrown = Color(0xFFE3D3C0);
  static const accentGreen = Color(0xFF2E6B4E);
  static const softGreenFill = Color(0xFFEBF2EC);
  static const dangerRed = Color(0xFF9E2A2B);
  static const softDangerFill = Color(0xFFFBEAE9);
}

class CulturalPlace {
  const CulturalPlace({
    required this.id,
    required this.nameTr,
    required this.nameEn,
    required this.districtTr,
    required this.districtEn,
    required this.categoryKey,
    required this.coordinate,
    required this.descTr,
    required this.descEn,
    required this.assetPath,
    required this.tint,
    this.isFree = false,
    this.isCalmOrUncrowded = false,
    this.isPhotoSpot = false,
    this.canWalk = true,
    this.canDrive = true,
  });

  final String id;
  final String nameTr;
  final String nameEn;
  final String districtTr;
  final String districtEn;
  final String categoryKey;
  final GeoCoordinate coordinate;
  final String descTr;
  final String descEn;
  final String? assetPath;
  final Color tint;
  final bool isFree;
  final bool isCalmOrUncrowded;
  final bool isPhotoSpot;
  final bool canWalk;
  final bool canDrive;

  String name(bool isEn) => isEn ? nameEn : nameTr;
  String district(bool isEn) => isEn ? districtEn : districtTr;
  String description(bool isEn) => isEn ? descEn : descTr;
}

class SampleNotificationItem {
  const SampleNotificationItem({
    required this.id,
    required this.titleTr,
    required this.titleEn,
    required this.msgTr,
    required this.msgEn,
    required this.timeTr,
    required this.timeEn,
  });

  final String id;
  final String titleTr;
  final String titleEn;
  final String msgTr;
  final String msgEn;
  final String timeTr;
  final String timeEn;

  String title(bool isEn) => isEn ? titleEn : titleTr;
  String message(bool isEn) => isEn ? msgEn : msgTr;
  String time(bool isEn) => isEn ? timeEn : timeTr;
}

/// İstanbul genelindeki kültürel mekânlar ve gerçekçi koordinatları
const List<CulturalPlace> kPlaces = [
  CulturalPlace(
    id: 'sultanahmet_camii',
    nameTr: 'Sultanahmet Camii',
    nameEn: 'Sultanahmet Mosque',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0054, longitude: 28.9768),
    descTr:
        'Altı minaresi, avlusu ve iç mekânındaki İznik çinileriyle tanınan tarihi camidir. Sultanahmet Meydanı’nın silüetini belirleyen en önemli yapılardan biridir.',
    descEn:
        'Famous for its six minarets, spacious courtyard, and Iznik tile work, anchoring the skyline of Sultanahmet Square.',
    assetPath: 'assets/images/sultanahmetcamii.jpg',
    tint: Color(0xFF7B4B2A),
    isFree: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'ayasofya',
    nameTr: 'Ayasofya Camii',
    nameEn: 'Ayasofya Mosque',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0086, longitude: 28.9802),
    descTr:
        'Köklü mimari geçmişi, geniş kubbesi ve zarif detaylarıyla İstanbul’un en bilinen yapılarından biridir. Yüzyıllar boyunca farklı dönemlerin izlerini kendi içinde barındırmıştır.',
    descEn:
        'One of Istanbul’s most celebrated landmarks, renowned for its vast dome and historic craftsmanship in Sultanahmet.',
    assetPath: 'assets/images/ayasofya_cami.jpg',
    tint: Color(0xFF8A5A36),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'tiem',
    nameTr: 'Türk ve İslam Eserleri Müzesi',
    nameEn: 'Turkish and Islamic Arts Museum',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0061, longitude: 28.9746),
    descTr:
        'Sultanahmet Meydanı’ndaki tarihi İbrahim Paşa Sarayı’nda yer alan seçkin bir müzedir. Hat, halı, çini ve ahşap işçiliğinin önemli örneklerini sergiler.',
    descEn:
        'Located in the historic Ibrahim Pasha Palace near Sultanahmet Square, showcasing calligraphy, carpets, tiles, and woodwork.',
    assetPath: 'assets/images/türk-islameserlerimüzesi.jpg',
    tint: Color(0xFF6B4226),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'yerebatan',
    nameTr: 'Yerebatan Sarnıcı',
    nameEn: 'Basilica Cistern',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'historic',
    coordinate: GeoCoordinate(latitude: 41.0084, longitude: 28.9779),
    descTr:
        'Bizans döneminde inşa edilen, görkemli sütun ormanı ve Medusa başlarıyla tanınan tarihi yer altı su yapısıdır. Loş ışıklandırması ve atmosferiyle ziyaretçileri geçmişe götürür.',
    descEn:
        'A historic underground cistern built in the Byzantine era, famous for its forest of columns and Medusa heads.',
    assetPath: 'assets/images/yerebatansarnıcı.jpg',
    tint: Color(0xFF6B4226),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'aya_irini',
    nameTr: 'Aya İrini',
    nameEn: 'Hagia Irene',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0099, longitude: 28.9811),
    descTr:
        'Topkapı Sarayı’nın birinci avlusunda yer alan, köklü geçmişe sahip erken dönem bazilika yapısıdır. Sade taş mimarisi ve akustik salonuyla tanınır.',
    descEn:
        'Located in the first courtyard of Topkapı Palace, noted for its early Christian basilica origins and acoustic hall.',
    assetPath: 'assets/images/ayairini.jpg',
    tint: Color(0xFF6E472B),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'topkapi_sarayi',
    nameTr: 'Topkapı Sarayı',
    nameEn: 'Topkapı Palace',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'palaces',
    coordinate: GeoCoordinate(latitude: 41.0115, longitude: 28.9833),
    descTr:
        'Osmanlı İmparatorluğu’nun yüzyıllar boyunca yönetim ve yaşam merkezi olmuş geniş saray kompleksidir. Avluları, köşkleri ve zengin hazine koleksiyonlarıyla öne çıkar.',
    descEn:
        'The sprawling imperial palace complex that served as the administrative heart of the Ottoman Empire.',
    assetPath: 'assets/images/topkapı.jpg',
    tint: Color(0xFF6B4226),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'arkeoloji_muzeleri',
    nameTr: 'İstanbul Arkeoloji Müzeleri',
    nameEn: 'Istanbul Archaeology Museums',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0118, longitude: 28.9815),
    descTr:
        'Antik çağ uygarlıklarına ait zengin heykel, lahit ve arkeolojik eser koleksiyonlarını bir araya getiren müze kompleksidir. Osman Hamdi Bey’in öncülüğünde kurulmuş köklü bir kurumdur.',
    descEn:
        'A major museum complex housing rich collections of classical sculptures, sarcophagi, and ancient artifacts.',
    assetPath: 'assets/images/istanbularkeolojimüzeleri.jpg',
    tint: Color(0xFF6E472B),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'gulhane_parki',
    nameTr: 'Gülhane Parkı',
    nameEn: 'Gülhane Park',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'nature',
    coordinate: GeoCoordinate(latitude: 41.0132, longitude: 28.9816),
    descTr:
        'Tarihi yarımadanın en bilinen yeşil alanlarından biri olan park, gölgeli yürüyüş yolları ve sakin atmosferiyle öne çıkar. Boğaz’a yakın konumuyla keyifli bir mola noktasıdır.',
    descEn:
        'One of the historic peninsula’s best-known parks, offering shaded paths and a calm setting near the Bosphorus.',
    assetPath: 'assets/images/gülhaneparkı.jpg',
    tint: Color(0xFF3E6B48),
    isFree: true,
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'kapalicarsi',
    nameTr: 'Kapalıçarşı',
    nameEn: 'Grand Bazaar',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'historic',
    coordinate: GeoCoordinate(latitude: 41.0107, longitude: 28.9681),
    descTr:
        'Tonozlu sokakları, hanları ve geleneksel zanaat dükkânlarıyla İstanbul’un en köklü kapalı çarşılarından biridir. Halı, takı, seramik ve baharat kültürüyle canlı bir dokuya sahiptir.',
    descEn:
        'One of the world’s oldest covered markets, filled with vaulted arcades, historic khans, and artisan shops.',
    assetPath: 'assets/images/kapalıçarşı.jpg',
    tint: Color(0xFF8A5A36),
    isFree: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'suleymaniye_camii',
    nameTr: 'Süleymaniye Camii',
    nameEn: 'Süleymaniye Mosque',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0162, longitude: 28.9639),
    descTr:
        'Mimar Sinan’ın kalfalık eseri olarak anılan, külliye yapılarıyla birlikte yükselen görkemli camidir. Haliç ve Boğaz manzarasına hâkim tepede yer alır.',
    descEn:
        'Designed by Mimar Sinan and set within a historic complex overlooking the Golden Horn and Bosphorus.',
    assetPath: 'assets/images/süleymaniyecamii.jpg',
    tint: Color(0xFF6B4226),
    isFree: true,
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'istanbul_modern',
    nameTr: 'İstanbul Modern',
    nameEn: 'Istanbul Modern',
    districtTr: 'Beyoğlu',
    districtEn: 'Beyoğlu',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0261, longitude: 28.9756),
    descTr:
        'Karaköy sahilinde yer alan, modern ve çağdaş sanat sergilerine ev sahipliği yapan kültür merkezidir. Fotoğraf, heykel ve mimari alanlarında güncel seçkiler sunar.',
    descEn:
        'A contemporary art museum on the Karaköy waterfront featuring modern exhibitions and Bosphorus views.',
    assetPath: 'assets/images/istanbulmodern.jpg',
    tint: Color(0xFF5C6B73),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'galata_kulesi',
    nameTr: 'Galata Kulesi',
    nameEn: 'Galata Tower',
    districtTr: 'Beyoğlu',
    districtEn: 'Beyoğlu',
    categoryKey: 'historic',
    coordinate: GeoCoordinate(latitude: 41.0256, longitude: 28.9741),
    descTr:
        'Orta Çağ’dan günümüze ulaşan taş gövdesi ve panoramik manzarasıyla İstanbul’un en bilinen tarihi yapılarından biridir. Boğaz ve Tarihi Yarımada’yı bir arada izleme imkânı sunar.',
    descEn:
        'One of Istanbul’s most recognizable historic landmarks, offering sweeping views over the Bosphorus.',
    assetPath: 'assets/images/galata.jpg',
    tint: Color(0xFF7B4B2A),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'neve_salom_sinagogu',
    nameTr: 'Neve Şalom Sinagogu',
    nameEn: 'Neve Shalom Synagogue',
    districtTr: 'Beyoğlu',
    districtEn: 'Beyoğlu',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0273, longitude: 28.9718),
    descTr:
        'Galata ve Karaköy hattında yer alan, bölgedeki Yahudi mirasının önemli yapılarındandır. Beyoğlu’nun kültürel çeşitliliğini gösteren duraklardan biridir.',
    descEn:
        'Situated in the Galata–Karaköy area, highlighting the diverse cultural history of Beyoğlu.',
    assetPath: 'assets/images/neve-salom.jpg',
    tint: Color(0xFF7D5A50),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'pera_muzesi',
    nameTr: 'Pera Müzesi',
    nameEn: 'Pera Museum',
    districtTr: 'Beyoğlu',
    districtEn: 'Beyoğlu',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0319, longitude: 28.9754),
    descTr:
        'Tepebaşı’ndaki tarihi binasında oryantalist resim koleksiyonları, Kütahya çini ve seramikleri ile süreli sergiler sunar. Sanatseverler için keyifli bir kültür durağıdır.',
    descEn:
        'Housed in a historic Tepebaşı building, featuring Orientalist paintings, Kutahya tiles, and exhibitions.',
    assetPath: 'assets/images/Pera_Müzesi.jpg',
    tint: Color(0xFF7B4B2A),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'fener_patrikhanesi',
    nameTr: 'Fener Rum Patrikhanesi',
    nameEn: 'Ecumenical Patriarchate of Fener',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0282, longitude: 28.9517),
    descTr:
        'Haliç kıyısındaki Fener semtinde yer alan tarihi merkezdir. Renkli sokak dokusu ve çevresindeki tarihi yapılarla kentin çok kültürlü mirasını yansıtır.',
    descEn:
        'Located in the Fener district along the Golden Horn, reflecting Istanbul’s layered cultural heritage.',
    assetPath: 'assets/images/fenerrumpatrikhanesi.jpg',
    tint: Color(0xFF6B4226),
    isFree: true,
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'kariye_camii',
    nameTr: 'Kariye Camii',
    nameEn: 'Kariye Mosque',
    districtTr: 'Fatih',
    districtEn: 'Fatih',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0314, longitude: 28.9393),
    descTr:
        'Edirnekapı yakınlarında yer alan, ince duvar mozaikleri ve freskleriyle tanınan tarihi yapıdır. Edirnekapı’nın sakin sokakları arasında özel bir duraktır.',
    descEn:
        'Situated near Edirnekapı, renowned for its detailed mosaics and frescoes in a quiet neighborhood.',
    assetPath: 'assets/images/kariyecamii.jpg',
    tint: Color(0xFF7B4B2A),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'dolmabahce_sarayi',
    nameTr: 'Dolmabahçe Sarayı',
    nameEn: 'Dolmabahçe Palace',
    districtTr: 'Beşiktaş',
    districtEn: 'Beşiktaş',
    categoryKey: 'palaces',
    coordinate: GeoCoordinate(latitude: 41.0392, longitude: 29.0005),
    descTr:
        'Boğaz kıyısında uzanan görkemli cephesi ve gösterişli salonlarıyla dikkat çeken tarihi saraydır. Batı ve Osmanlı mimari üsluplarını bir araya getirir.',
    descEn:
        'A grand waterfront palace along the Bosphorus known for its ceremonial halls and ornate interiors.',
    assetPath: 'assets/images/dolmabahçesarayi.jpg',
    tint: Color(0xFF8A5A36),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'rahmi_koc_muzesi',
    nameTr: 'Rahmi M. Koç Müzesi',
    nameEn: 'Rahmi M. Koç Museum',
    districtTr: 'Beyoğlu',
    districtEn: 'Beyoğlu',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0419, longitude: 28.9488),
    descTr:
        'Haliç kıyısındaki tarihi tersane yapılarında konumlanan sanayi, ulaşım ve iletişim müzesidir. Klasik otomobillerden deniz araçlarına kadar geniş bir koleksiyona sahiptir.',
    descEn:
        'A museum of transport, industry, and communications along historic Golden Horn dockyard buildings.',
    assetPath: 'assets/images/rahmikoçmüzesi.webp',
    tint: Color(0xFF6B4226),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'yildiz_parki',
    nameTr: 'Yıldız Parkı',
    nameEn: 'Yıldız Park',
    districtTr: 'Beşiktaş',
    districtEn: 'Beşiktaş',
    categoryKey: 'nature',
    coordinate: GeoCoordinate(latitude: 41.0488, longitude: 29.0156),
    descTr:
        'Beşiktaş ile Ortaköy arasında yer alan, tarihi köşkleri ve koruluk dokusuyla bilinen geniş parktır. Şehir içinde doğayla iç içe dinlendirici bir yürüyüş alanı sunar.',
    descEn:
        'Located between Beşiktaş and Ortaköy, known for historic kiosks and wooded trails.',
    assetPath: 'assets/images/yildiz-parki-besiktas-2.jpg',
    tint: Color(0xFF3E6B48),
    isFree: true,
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'ortakoy_camii',
    nameTr: 'Ortaköy Camii',
    nameEn: 'Ortaköy Mosque',
    districtTr: 'Beşiktaş',
    districtEn: 'Beşiktaş',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0473, longitude: 29.0268),
    descTr:
        'Boğaziçi Köprüsü’nün hemen yanında, su kenarında yer alan zarif neo-barok camidir. Geniş pencerelerinden giren ışık ve kıyı konumuyla semtin simgesidir.',
    descEn:
        'Positioned right by the Bosphorus waterfront near the bridge, known for its Neo-Baroque details.',
    assetPath: 'assets/images/ortaköycamii.jpg',
    tint: Color(0xFF7D5A50),
    isFree: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'rumeli_hisari',
    nameTr: 'Rumeli Hisarı',
    nameEn: 'Rumeli Fortress',
    districtTr: 'Sarıyer',
    districtEn: 'Sarıyer',
    categoryKey: 'historic',
    coordinate: GeoCoordinate(latitude: 41.0849, longitude: 29.0567),
    descTr:
        'Boğaz’ın en dar noktasında yükselen etkileyici surları ve kuleleriyle İstanbul’un savunma tarihinin önemli simgelerindendir. Yürüyüş yolları ve manzarasıyla ziyaretçilerini ağırlar.',
    descEn:
        'Rising above the narrowest stretch of the Bosphorus, offering dramatic views over the strait.',
    assetPath: 'assets/images/rumalihisari.jpg',
    tint: Color(0xFF6E472B),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'emirgan_korusu',
    nameTr: 'Emirgan Korusu',
    nameEn: 'Emirgan Grove',
    districtTr: 'Sarıyer',
    districtEn: 'Sarıyer',
    categoryKey: 'nature',
    coordinate: GeoCoordinate(latitude: 41.1083, longitude: 29.0548),
    descTr:
        'Boğaz kıyısında geniş bir alana yayılan koru; farklı ağaç türleri, süs havuzları ve tarihi köşkleriyle doğa yürüyüşleri için tercih edilir. Mevsim geçişlerinde renkli manzaralar sunar.',
    descEn:
        'A large wooded grove along the Bosphorus with varied trees, ponds, and historic pavilions.',
    assetPath: 'assets/images/emirgankorusu.jpg',
    tint: Color(0xFF3E6B48),
    isFree: true,
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'sakip_sabanci_muzesi',
    nameTr: 'Sakıp Sabancı Müzesi',
    nameEn: 'Sakıp Sabancı Museum',
    districtTr: 'Sarıyer',
    districtEn: 'Sarıyer',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.1046, longitude: 29.0564),
    descTr:
        'Emirgan’da Boğaz’a nazır köşk içinde yer alan müze; hat sanatı, resim koleksiyonları ve uluslararası sergileriyle öne çıkar. Bahçesindeki heykelleriyle de dikkat çeker.',
    descEn:
        'Set in a scenic mansion overlooking the Bosphorus in Emirgan, showcasing calligraphy and art.',
    assetPath: 'assets/images/sakıpsabancımüzesi.jpg',
    tint: Color(0xFF3E6B48),
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'beylerbeyi_sarayi',
    nameTr: 'Beylerbeyi Sarayı',
    nameEn: 'Beylerbeyi Palace',
    districtTr: 'Üsküdar',
    districtEn: 'Üsküdar',
    categoryKey: 'palaces',
    coordinate: GeoCoordinate(latitude: 41.0426, longitude: 29.0398),
    descTr:
        'Boğaz’ın Anadolu yakasında yer alan, yazlık saray olarak inşa edilmiş zarif yapısıyla tanınır. Mermer dokusu ve kıyı bahçeleriyle huzurlu bir atmosfer sunar.',
    descEn:
        'Located on the Anatolian shore of the Bosphorus, this refined summer palace features marble details.',
    assetPath: 'assets/images/beylerbeyisarayi.jpg',
    tint: Color(0xFF7D5A50),
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
    canWalk: false,
  ),
  CulturalPlace(
    id: 'kiz_kulesi',
    nameTr: 'Kız Kulesi',
    nameEn: 'Maiden’s Tower',
    districtTr: 'Üsküdar',
    districtEn: 'Üsküdar',
    categoryKey: 'historic',
    coordinate: GeoCoordinate(latitude: 41.0211, longitude: 29.0041),
    descTr:
        'Boğaz’ın ortasındaki küçük adacık üzerinde yer alan ve pek çok hikâyeye konu olmuş simgesel yapıdır. Gün batımında ve gece ışıklandırmasında kendine özgü bir görünüm sunar.',
    descEn:
        'Standing on a small islet in the Bosphorus, this iconic tower has inspired legends for centuries.',
    assetPath: 'assets/images/kızkulesi.jpg',
    tint: Color(0xFF7B4B2A),
    isPhotoSpot: true,
    canWalk: false,
    canDrive: false,
  ),

  // Kağıthane ve yakın çevre kültürel miras noktaları
  CulturalPlace(
    id: 'cendere_sanat_muzesi',
    nameTr: 'Cendere Sanat Müzesi',
    nameEn: 'Cendere Art Museum',
    districtTr: 'Kağıthane',
    districtEn: 'Kağıthane',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0878, longitude: 28.9786),
    descTr:
        'Cendere hattı çevresinde çağdaş sanat sergileri, atölyeler ve kültürel buluşmalara ev sahipliği yapan sanat alanıdır.',
    descEn:
        'An art space around the Cendere corridor hosting contemporary exhibitions, workshops, and cultural gatherings.',
    assetPath: 'assets/images/cendere_sanat.jpg',
    tint: Color(0xFF7B4B2A),
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'kagithane_acik_hava_muzesi',
    nameTr: 'Kağıthane Açık Hava Müzesi',
    nameEn: 'Kağıthane Open-Air Museum',
    districtTr: 'Kağıthane',
    districtEn: 'Kağıthane',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0802, longitude: 28.9704),
    descTr:
        'Sadabad ve Kağıthane çevresinin kültürel ve tarihi mirasını açık alanda ziyaretçilerle buluşturan tematik duraktır.',
    descEn:
        'An open-air cultural stop showcasing the heritage of Sadabad and Kağıthane.',
    assetPath: 'assets/images/kagıthane_acik.jpg',
    tint: Color(0xFF3E6B48),
    isFree: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'aziziye_sadabad_camii',
    nameTr: 'Aziziye (Sadabad) Camii',
    nameEn: 'Aziziye (Sadabad) Mosque',
    districtTr: 'Kağıthane',
    districtEn: 'Kağıthane',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0790, longitude: 28.9718),
    descTr:
        'Kağıthane merkezinde yer alan, Sadabad dokusunun önemli inanç ve mimari miras yapılarından biridir.',
    descEn:
        'An important faith and architectural heritage landmark in central Kağıthane.',
    assetPath: 'assets/images/aziziye_camii.jpg',
    tint: Color(0xFF6B4226),
    isFree: true,
  ),
  CulturalPlace(
    id: 'daye_hatun_camii',
    nameTr: 'Daye Hatun Camii',
    nameEn: 'Daye Hatun Mosque',
    districtTr: 'Kağıthane',
    districtEn: 'Kağıthane',
    categoryKey: 'heritage',
    coordinate: GeoCoordinate(latitude: 41.0842, longitude: 28.9690),
    descTr:
        'Semtin tarihi dokusunu yansıtan, sakin atmosferi ve geleneksel çizgileriyle öne çıkan cami yapısıdır.',
    descEn:
        'A neighborhood mosque reflecting local heritage with traditional lines and a calm setting.',
    assetPath: 'assets/images/daye_hatun.jpg',
    tint: Color(0xFF7D5A50),
    isFree: true,
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'kagithane_kultur_merkezi',
    nameTr: 'Kağıthane Belediyesi Kültür Merkezi',
    nameEn: 'Kağıthane Municipality Cultural Center',
    districtTr: 'Kağıthane',
    districtEn: 'Kağıthane',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0815, longitude: 28.9739),
    descTr:
        'Söyleşiler, sahne etkinlikleri, sergiler ve kültürel buluşmaların düzenlendiği merkezdir.',
    descEn:
        'A cultural hub hosting talks, stage performances, exhibitions, and community events.',
    assetPath: 'assets/images/kagıthane_kultur.jpg',
    tint: Color(0xFF8A5A36),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'hisart_canli_tarih_muzesi',
    nameTr: 'Hisart Canlı Tarih Müzesi',
    nameEn: 'Hisart Living History Museum',
    districtTr: 'Kağıthane',
    districtEn: 'Kağıthane',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0935, longitude: 28.9665),
    descTr:
        'Tarihi canlandırmalar, üniformalar ve koleksiyon objeleriyle zengin bir tarih müzesidir.',
    descEn:
        'A history museum featuring dioramas, uniforms, and rich historical collections.',
    assetPath: 'assets/images/hisart_muzesi.png',
    tint: Color(0xFF6B4226),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'macar_kultur_merkezi',
    nameTr: 'Macar Kültür Merkezi',
    nameEn: 'Hungarian Cultural Center',
    districtTr: 'Kağıthane / Levent Yakını',
    districtEn: 'Near Kağıthane / Levent',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0865, longitude: 28.9960),
    descTr:
        'Müzik, edebiyat, sergi ve kültürel etkinliklerle farklı kültürleri bir araya getiren merkezdir.',
    descEn:
        'Cultural center presenting music, literature, exhibitions, and arts.',
    assetPath: 'assets/images/macar_kultur.jpg',
    tint: Color(0xFF5C6B73),
    isCalmOrUncrowded: true,
  ),
  CulturalPlace(
    id: 'miniaturk',
    nameTr: 'Miniatürk',
    nameEn: 'Miniatürk',
    districtTr: 'Sütlüce / Haliç',
    districtEn: 'Sütlüce / Golden Horn',
    categoryKey: 'historic',
    coordinate: GeoCoordinate(latitude: 41.0581, longitude: 28.9498),
    descTr:
        'Türkiye ve Osmanlı coğrafyasından seçkin mimari eserlerin ölçekli maketlerinin yer aldığı açık hava parkıdır.',
    descEn:
        'Open-air miniature park showcasing scale models of iconic architectural landmarks.',
    assetPath: 'assets/images/miniaturk.jpg',
    tint: Color(0xFF3E6B48),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'ibb_dijital_deneyim_merkezi',
    nameTr: 'İBB Dijital Deneyim Merkezi',
    nameEn: 'IMM Digital Experience Center',
    districtTr: 'Sütlüce',
    districtEn: 'Sütlüce',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0568, longitude: 28.9482),
    descTr:
        'Etkileşimli dijital sanat, sanal gerçeklik ve yeni medya deneyimlerinin sunulduğu alandır.',
    descEn:
        'Interactive new-media space featuring digital art, virtual reality, and immersive experiences.',
    assetPath: 'assets/images/ibb_dijital.jpg',
    tint: Color(0xFF5C6B73),
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'santralistanbul_enerji_muzesi',
    nameTr: 'santralistanbul Enerji Müzesi',
    nameEn: 'santralistanbul Energy Museum',
    districtTr: 'Eyüpsultan / Haliç',
    districtEn: 'Eyüpsultan / Golden Horn',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0642, longitude: 28.9452),
    descTr:
        'Tarihi elektrik santralinin dönüşümüyle oluşan endüstriyel miras ve kültür kampüsüdür.',
    descEn:
        'Industrial heritage and cultural campus transformed from a historic power plant.',
    assetPath: 'assets/images/santral_istanbul.jpg',
    tint: Color(0xFF6E472B),
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
  CulturalPlace(
    id: 'is_sanat_kultur_merkezi',
    nameTr: 'İş Sanat Kültür Merkezi (Levent)',
    nameEn: 'İş Sanat Cultural Center (Levent)',
    districtTr: 'Levent',
    districtEn: 'Levent',
    categoryKey: 'art',
    coordinate: GeoCoordinate(latitude: 41.0812, longitude: 29.0105),
    descTr:
        'Konserler, sahne sanatları ve kültür-sanat programlarıyla öne çıkan kültür merkezidir.',
    descEn:
        'Cultural center known for concerts, performing arts, and cultural programs.',
    assetPath: 'assets/images/is_sanat.jpg',
    tint: Color(0xFF7B4B2A),
  ),
  CulturalPlace(
    id: 'masumiyet_muzesi',
    nameTr: 'Masumiyet Müzesi',
    nameEn: 'Museum of Innocence',
    districtTr: 'Çukurcuma / Beyoğlu',
    districtEn: 'Çukurcuma / Beyoğlu',
    categoryKey: 'museums',
    coordinate: GeoCoordinate(latitude: 41.0313, longitude: 28.9776),
    descTr:
        'Gündelik nesneler üzerinden İstanbul belleğini ve roman dünyasını anlatan özel müzedir.',
    descEn:
        'Museum weaving Istanbul memories and literary narrative through everyday objects.',
    assetPath: 'assets/images/masumiyet_muz.jpg',
    tint: Color(0xFF7D5A50),
    isCalmOrUncrowded: true,
    isPhotoSpot: true,
  ),
];

const List<SampleNotificationItem> kNotifications = [
  SampleNotificationItem(
    id: 'n1',
    titleTr: 'Tarihin hemen yanı başındasın!',
    titleEn: 'History is right beside you!',
    msgTr:
        'Yerebatan Sarnıcı sana çok yakın. İstanbul’un yer altındaki büyüleyici tarihini keşfetmeye ne dersin?',
    msgEn:
        'Basilica Cistern is right near you. Ready to explore Istanbul’s captivating underground history?',
    timeTr: 'Şimdi',
    timeEn: 'Just now',
  ),
  SampleNotificationItem(
    id: 'n2',
    titleTr: 'Kahve molana küçük bir keşif ekle!',
    titleEn: 'Add a small discovery to your coffee break!',
    msgTr:
        'Bulunduğun bölgede keşfedebileceğin tarihi duraklar var. Yakınlarına birlikte bakalım mı?',
    msgEn:
        'There are historic stops to discover in your current area. Shall we take a look nearby?',
    timeTr: '12 dk önce',
    timeEn: '12 min ago',
  ),
  SampleNotificationItem(
    id: 'n3',
    titleTr: 'Yeni bir kültürel keşif seni bekliyor!',
    titleEn: 'A new cultural discovery awaits you!',
    msgTr:
        'Çevrende henüz keşfetmediğin kültürel noktalar olabilir. Bir göz atmaya ne dersin?',
    msgEn:
        'There may be cultural spots nearby you haven’t explored yet. Care to take a look?',
    timeTr: '35 dk önce',
    timeEn: '35 min ago',
  ),
];

class CulNearApp extends StatelessWidget {
  const CulNearApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        return MaterialApp(
          title: 'CulNear',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            scaffoldBackgroundColor: AppColors.background,
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppColors.primaryBrown,
              primary: AppColors.primaryBrown,
              surface: AppColors.background,
            ),
            useMaterial3: true,
          ),
          home: appController.isAuthenticated
              ? const MainShellScreen()
              : const LoginScreen(),
        );
      },
    );
  }
}

/// Kültür ve Konumu Birleştiren Logo
class CulNearLogo extends StatelessWidget {
  const CulNearLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.cardFill,
        border: Border.all(color: AppColors.borderBrown, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.darkBrown.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.account_balance,
            size: size * 0.44,
            color: AppColors.primaryBrown,
          ),
          Positioned(
            bottom: size * 0.13,
            right: size * 0.16,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: AppColors.cardFill,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_on,
                size: size * 0.22,
                color: AppColors.darkBrown,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Giriş ekranının altındaki sade dil seçici kutucuğu (anlık yenilenir)
class CompactLanguageDropdown extends StatelessWidget {
  const CompactLanguageDropdown({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final currentLang = appController.languageCode;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.cardFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderBrown),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: currentLang,
              isDense: true,
              icon: const Icon(
                Icons.arrow_drop_down_rounded,
                color: AppColors.darkBrown,
                size: 20,
              ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.darkBrown,
              ),
              items: const [
                DropdownMenuItem(
                  value: 'tr',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.language,
                        size: 15,
                        color: AppColors.primaryBrown,
                      ),
                      SizedBox(width: 6),
                      Text('Türkçe'),
                    ],
                  ),
                ),
                DropdownMenuItem(
                  value: 'en',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.language,
                        size: 15,
                        color: AppColors.primaryBrown,
                      ),
                      SizedBox(width: 6),
                      Text('English'),
                    ],
                  ),
                ),
              ],
              onChanged: (val) {
                if (val != null && val != currentLang) {
                  appController.setLanguage(val);
                }
              },
            ),
          ),
        );
      },
    );
  }
}

/// Sabit boyutlu, esnemeyen yerel kültürel mekân görseli
class CulturalPlaceImage extends StatelessWidget {
  const CulturalPlaceImage({
    super.key,
    required this.place,
    this.height = 140,
    this.borderRadius = BorderRadius.zero,
  });

  final CulturalPlace place;
  final double height;
  final BorderRadius borderRadius;

  Widget _buildFallbackPlaceholder(BuildContext context) {
    return Container(
      color: place.tint.withValues(alpha: 0.24),
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: Text(
        place.name(appController.languageCode == 'en'),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: AppColors.darkBrown,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = place.assetPath;

    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: path == null || path.isEmpty
            ? _buildFallbackPlaceholder(context)
            : Image.asset(
                path,
                fit: BoxFit.cover,
                errorBuilder: (ctx, _, __) => _buildFallbackPlaceholder(ctx),
              ),
      ),
    );
  }
}

/// 1. GİRİŞ EKRANI + ANLIK DİL DEĞİŞİMİ + ŞİFREMİ UNUTTUM
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController(text: 'nur@culnear.app');
  final _passwordController = TextEditingController(text: '123456');
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onLoginSuccess() {
    appController.signInSession(emailOrName: _emailController.text);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShellScreen()),
      (route) => false,
    );
  }

  void _openForgotPasswordDialog(AppStrings s) {
    final resetEmailController =
        TextEditingController(text: _emailController.text.trim());

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.cardFill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            s.forgotPasswordTitle,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.darkBrown,
              fontSize: 18,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.forgotPasswordDesc,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedBrown,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: resetEmailController,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(
                  color: AppColors.darkBrown,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: s.emailHint,
                  filled: true,
                  fillColor: AppColors.background,
                  prefixIcon: const Icon(
                    Icons.mail_outline,
                    color: AppColors.mutedBrown,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.borderBrown),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primaryBrown,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                s.cancelLabel,
                style: const TextStyle(color: AppColors.mutedBrown),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final target = resetEmailController.text.trim().isEmpty
                    ? appController.userEmail
                    : resetEmailController.text.trim();
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(s.resetSentMsg(target))),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBrown,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(s.sendResetLink),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final s = AppStrings(appController.languageCode);

        return Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              child: Column(
                children: [
                  const SizedBox(height: 14),
                  const CulNearLogo(),
                  const SizedBox(height: 12),
                  Text(
                    s.appName,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                  ),
                  Text(
                    s.tagline,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    s.welcomeBackTitle,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.welcomeBackSubtitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: AppColors.mutedBrown,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  _buildInputField(
                    controller: _emailController,
                    hintText: s.emailOrPhoneHint,
                    prefixIcon: Icons.mail_outline,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 14),
                  _buildInputField(
                    controller: _passwordController,
                    hintText: s.passwordHint,
                    prefixIcon: Icons.lock_outline,
                    obscureText: _obscurePassword,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.mutedBrown,
                        size: 20,
                      ),
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _openForgotPasswordDialog(s),
                      child: Text(
                        s.forgotPassword,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.primaryBrown,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _onLoginSuccess,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBrown,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
                        ),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            s.logIn,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward, size: 18),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        s.noAccountPrompt,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.mutedBrown,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: Text(
                          s.signUp,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBrown,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  const CompactLanguageDropdown(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hintText,
    required IconData prefixIcon,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      style: const TextStyle(color: AppColors.darkBrown, fontSize: 14.5),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          color: AppColors.mutedBrown.withValues(alpha: 0.75),
          fontSize: 14,
        ),
        filled: true,
        fillColor: AppColors.cardFill,
        prefixIcon: Icon(prefixIcon, color: AppColors.mutedBrown, size: 20),
        suffixIcon: suffixIcon,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderBrown),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.primaryBrown,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}

/// KAYIT EKRANI
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController(text: 'Nur Akan');
  final _emailController = TextEditingController(text: 'nur@culnear.app');
  final _phoneController = TextEditingController(text: '505 123 45 67');
  final _passwordController = TextEditingController(text: '123456');
  final _confirmPasswordController = TextEditingController(text: '123456');
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _acceptedTerms = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final s = AppStrings(appController.languageCode);

        return Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: AppColors.darkBrown,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const CulNearLogo(size: 62),
                  const SizedBox(height: 8),
                  Text(
                    s.appName,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                  ),
                  Text(
                    s.joinUsSubtitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildField(
                    controller: _nameController,
                    hintText: s.fullNameHint,
                    icon: Icons.person_outline,
                  ),
                  const SizedBox(height: 10),
                  _buildField(
                    controller: _emailController,
                    hintText: s.emailHint,
                    icon: Icons.mail_outline,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cardFill,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderBrown),
                        ),
                        child: const Text(
                          '+90',
                          style: TextStyle(
                            color: AppColors.darkBrown,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildField(
                          controller: _phoneController,
                          hintText: s.phoneHint,
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildField(
                    controller: _passwordController,
                    hintText: s.passwordHint,
                    icon: Icons.lock_outline,
                    obscureText: _obscurePassword,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.mutedBrown,
                        size: 20,
                      ),
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildField(
                    controller: _confirmPasswordController,
                    hintText: s.confirmPasswordHint,
                    icon: Icons.lock_outline,
                    obscureText: _obscureConfirm,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirm
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.mutedBrown,
                        size: 20,
                      ),
                      onPressed: () {
                        setState(() => _obscureConfirm = !_obscureConfirm);
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Checkbox(
                        value: _acceptedTerms,
                        activeColor: AppColors.primaryBrown,
                        onChanged: (val) {
                          setState(() => _acceptedTerms = val ?? false);
                        },
                      ),
                      Expanded(
                        child: Text(
                          s.termsText,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.mutedBrown,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () {
                        appController.registerSession(
                          fullName: _nameController.text,
                          email: _emailController.text,
                        );
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const OnboardingPreferencesScreen(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBrown,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
                        ),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            s.signUp,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward, size: 18),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        s.haveAccountPrompt,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.mutedBrown,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Text(
                          s.logIn,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryBrown,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      style: const TextStyle(color: AppColors.darkBrown, fontSize: 14),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          color: AppColors.mutedBrown.withValues(alpha: 0.75),
          fontSize: 13.5,
        ),
        filled: true,
        fillColor: AppColors.cardFill,
        prefixIcon: Icon(icon, color: AppColors.mutedBrown, size: 20),
        suffixIcon: suffixIcon,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderBrown),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.primaryBrown,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}

/// İLK AÇILIŞ – KEŞİF TERCİHLERİ
class OnboardingPreferencesScreen extends StatefulWidget {
  const OnboardingPreferencesScreen({super.key});

  @override
  State<OnboardingPreferencesScreen> createState() =>
      _OnboardingPreferencesScreenState();
}

class _OnboardingPreferencesScreenState
    extends State<OnboardingPreferencesScreen> {
  void _goToHomeClearStack() {
    appController.updatePref(() => appController.isAuthenticated = true);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShellScreen()),
      (route) => false,
    );
  }

  int _getDraftMinutes() => appController.isWalking
      ? appController.walkMaxMinutes
      : appController.driveMaxMinutes;

  void _setDraftMinutes(int mins) {
    setState(() {
      appController.updatePref(() {
        if (appController.isWalking) {
          appController.walkMaxMinutes = mins;
        } else {
          appController.driveMaxMinutes = mins;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(appController.languageCode);
    final selectedMinutes = _getDraftMinutes();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _goToHomeClearStack();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 44),
            child: Column(
              children: [
                const CulNearLogo(size: 62),
                const SizedBox(height: 8),
                Text(
                  s.appName,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkBrown,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.onboardingTitle,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkBrown,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SwitchTile(
                        icon: Icons.notifications_active_outlined,
                        title: s.culturalNotifTitle,
                        subtitle: s.culturalNotifSub,
                        value: appController.culturalNotifications,
                        onChanged: (v) => setState(
                          () => appController.culturalNotifications = v,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _SwitchTile(
                        icon: Icons.my_location_rounded,
                        title: s.locationTrackingTitle,
                        subtitle: s.locationTrackingSub,
                        value: appController.locationTracking,
                        onChanged: (v) => setState(
                          () => appController.locationTracking = v,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _SwitchTile(
                        icon: Icons.nightlight_round,
                        title: s.quietHoursTitle,
                        subtitle: s.quietHoursSub,
                        value: appController.quietHours,
                        onChanged: (v) =>
                            setState(() => appController.updatePref(() => appController.quietHours = v)),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.proximityQuestion,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [250, 500, 1000, 2000].map((meters) {
                          final selected =
                              appController.notificationRadiusMeters == meters;
                          final label = meters >= 1000
                              ? '${meters ~/ 1000} km'
                              : '$meters m';
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _ChoicePill(
                                label: label,
                                selected: selected,
                                onTap: () => setState(
                                  () => appController.notificationRadiusMeters =
                                      meters,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.notifFrequencyLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          ('Sakin', s.freqCalm),
                          ('Dengeli', s.freqBalanced),
                          ('Aktif', s.freqActive),
                        ].map((pair) {
                          final selected =
                              appController.notificationFrequency == pair.$1;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _ChoicePill(
                                label: pair.$2,
                                selected: selected,
                                onTap: () => setState(
                                  () => appController.notificationFrequency =
                                      pair.$1,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.dwellTimeQuestion,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: ['15 dk', '30 dk', '1 saat', '2 saat'].map((t) {
                          final selected = appController.waitDuration == t;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _ChoicePill(
                                label: t,
                                selected: selected,
                                onTap: () => setState(
                                  () => appController.waitDuration = t,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.discoveryDistanceLabel,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _ModeButton(
                              icon: Icons.directions_walk_rounded,
                              label:
                                  '${s.walkingLabel} (${s.minutesLabel(appController.walkMaxMinutes)})',
                              selected: appController.isWalking,
                              onTap: () => setState(
                                () => appController.isWalking = true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _ModeButton(
                              icon: Icons.directions_car_outlined,
                              label:
                                  '${s.drivingLabel} (${s.minutesLabel(appController.driveMaxMinutes)})',
                              selected: !appController.isWalking,
                              onTap: () => setState(
                                () => appController.isWalking = false,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [5, 10, 15, 30, 60].map((mins) {
                          final selected = selectedMinutes == mins;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: _ChoicePill(
                                label: s.minutesLabel(mins),
                                selected: selected,
                                onTap: () => _setDraftMinutes(mins),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _goToHomeClearStack,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBrown,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      s.startExploring,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _goToHomeClearStack,
                  child: Text(
                    s.skipForNow,
                    style: const TextStyle(
                      color: AppColors.mutedBrown,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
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

/// CULNEAR KÜLTÜR ASİSTANI (Niyet Algılama + Aktif Konum Duyarlılığı + Mini Rota)
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key, required this.onOpenPlace});

  final ValueChanged<CulturalPlace> onOpenPlace;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessageItem> _messages = [];
  bool _initializedWelcome = false;
  int _pickCounter = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedWelcome) {
      final s = AppStrings(appController.languageCode);
      _messages.add(ChatMessageItem(text: s.aiWelcomeMsg, isUser: false));
      _initializedWelcome = true;
    }
  }

  @override
  void dispose() {
    _msgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool _isGreetingOnly(String q) {
    final normalized = q
        .replaceAll(RegExp(r'[^\wçğıöşüÇĞİÖŞÜ\s]'), ' ')
        .trim()
        .toLowerCase();
    const greetingTokens = {
      'selam',
      'selamlar',
      'merhaba',
      'hey',
      'hi',
      'hello',
      'günaydın',
      'iyi günler',
      'iyi akşamlar',
      'nasılsın',
      'naber',
      'nasıl gidiyor',
      'how are you',
    };
    if (greetingTokens.contains(normalized)) return true;
    final words = normalized.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.isNotEmpty && words.every((w) => greetingTokens.contains(w));
  }

  ChatMessageItem _buildAssistantReply(String rawPrompt, AppStrings s) {
    final q = rawPrompt.trim().toLowerCase();

    if (_isGreetingOnly(q)) {
      return ChatMessageItem(
        text: s.isEn
            ? 'Hello! I’m doing great, thanks for asking. Whenever you’re ready, tell me how much time you have or what kind of cultural spot you want to explore.'
            : 'Merhaba, iyiyim teşekkür ederim! Hazır olduğunda ne kadar vaktin olduğunu, nasıl bir atmosfer istediğini veya hangi tür bir yer aradığını yazabilirsin.',
        isUser: false,
      );
    }

    // Aktif konuma göre (Canlı GPS veya Demo Modu: Sultanahmet) yakınlığa göre sırala
    final sortedByProximity = List<CulturalPlace>.from(kPlaces)
      ..sort(
        (a, b) => appController
            .distanceForPlace(a)
            .compareTo(appController.distanceForPlace(b)),
      );

    final isRouteRequest = q.contains('rota') ||
        q.contains('mini rota') ||
        q.contains('route');

    if (isRouteRequest) {
      final routeCandidates = sortedByProximity.take(3).toList();
      if (routeCandidates.isEmpty) {
        return ChatMessageItem(
          text: s.noNearbyInDuration,
          isUser: false,
        );
      }
      final routeLine = List.generate(
        routeCandidates.length,
        (i) => '${i + 1}. ${routeCandidates[i].name(s.isEn)}',
      ).join(' → ');

      final locLabel = appController.currentLocationDisplay(s.isEn);
      return ChatMessageItem(
        text: s.isEn
            ? 'Here is a short discovery route around $locLabel:'
            : '$locLabel çevresi için küçük bir keşif rotası oluşturdum:',
        isUser: false,
        routeSummary: routeLine,
      );
    }

    int? maxMins;
    final numMatch =
        RegExp(r'(\d+)\s*(dk|dakika|min|minute|minutes)?').firstMatch(q);
    if (numMatch != null) {
      maxMins = int.tryParse(numMatch.group(1)!);
    }

    String? catKey;
    if (q.contains('müze') || q.contains('museum')) {
      catKey = 'museums';
    } else if (q.contains('saray') || q.contains('palace')) {
      catKey = 'palaces';
    } else if (q.contains('tarih') ||
        q.contains('sarnıç') ||
        q.contains('çarşı') ||
        q.contains('kule') ||
        q.contains('historic')) {
      catKey = 'historic';
    } else if (q.contains('cami') ||
        q.contains('sinagog') ||
        q.contains('patrik') ||
        q.contains('mosque') ||
        q.contains('heritage')) {
      catKey = 'heritage';
    } else if (q.contains('sanat') || q.contains('art') || q.contains('pera')) {
      catKey = 'art';
    } else if (q.contains('park') ||
        q.contains('koru') ||
        q.contains('doğa') ||
        q.contains('nature')) {
      catKey = 'nature';
    }

    final wantsFree = q.contains('ücretsiz') || q.contains('free');
    final wantsPhoto = q.contains('fotoğraf') ||
        q.contains('çekmelik') ||
        q.contains('photo');
    final wantsCalm = q.contains('sakin') ||
        q.contains('kalabalık') ||
        q.contains('calm') ||
        q.contains('quiet');

    List<CulturalPlace> pool = sortedByProximity;
    if (catKey != null) {
      pool = pool.where((p) => p.categoryKey == catKey).toList();
    }
    if (wantsFree) {
      pool = pool.where((p) => p.isFree).toList();
    }
    if (wantsPhoto) {
      pool = pool.where((p) => p.isPhotoSpot).toList();
    }
    if (wantsCalm) {
      pool = pool.where((p) => p.isCalmOrUncrowded).toList();
    }
    if (maxMins != null) {
      pool = pool
          .where((p) =>
              (appController.isWalking ? p.canWalk : p.canDrive) &&
              (appController.isWalking
                  ? appController.walkMinutesForPlace(p)
                  : appController.driveMinutesForPlace(p)) <=
              maxMins!)
          .toList();
    }

    if (pool.isEmpty) {
      return ChatMessageItem(
        text: s.isEn
            ? 'No cultural spot matched those exact filters near ${appController.currentLocationDisplay(s.isEn)}. Try broadening the time or category.'
            : '${appController.currentLocationDisplay(s.isEn)} çevresinde bu kriterlere uyan kültür noktası bulamadım. Süreyi veya kategoriyi esnetmeyi deneyebilirsin.',
        isUser: false,
      );
    }

    final place = pool[_pickCounter % pool.length];
    _pickCounter++;
    final dist = appController.distanceForPlace(place);
    final eta = s.travelEta(place, respectPreference: true);

    final replyText = s.isEn
        ? 'Based on ${appController.currentLocationDisplay(s.isEn)}, I suggest ${place.nameEn} (${s.metersLabel(dist)} • $eta). ${place.descEn}'
        : '${appController.currentLocationDisplay(s.isEn)} konumuna göre sana ${place.nameTr} (${s.metersLabel(dist)} • $eta) öneriyorum. ${place.descTr}';

    return ChatMessageItem(
      text: replyText,
      isUser: false,
      recommendedPlace: place,
    );
  }

  void _sendMessage(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final s = AppStrings(appController.languageCode);
    final assistantReply = _buildAssistantReply(trimmed, s);

    setState(() {
      _messages.add(ChatMessageItem(text: trimmed, isUser: true));
      _messages.add(assistantReply);
    });
    _msgController.clear();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 160,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final s = AppStrings(appController.languageCode);
        final quickPrompts = s.isEn
            ? [
                'Suggest a 15 min spot nearby',
                'Suggest a historic place',
                'Suggest a calm park',
                'Suggest a museum',
                'Suggest a free place',
                'Suggest a great photo spot',
                'Suggest an uncrowded place',
                'Create a 1-hour mini route',
              ]
            : [
                'Yakında 15 dk’lık bir yer öner',
                'Tarihi bir yer öner',
                'Sakin bir park öner',
                'Müze öner',
                'Ücretsiz bir yer öner',
                'Fotoğraf çekmelik bir yer öner',
                'Kalabalık olmayan bir yer öner',
                '1 saatlik mini rota oluştur',
              ];

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.background,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: AppColors.darkBrown,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.aiAssistantTitle,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkBrown,
                  ),
                ),
                Text(
                  s.aiAssistantSubtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.mutedBrown,
                  ),
                ),
              ],
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) {
                      final m = _messages[index];
                      return Align(
                        alignment: m.isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.84,
                          ),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: m.isUser
                                ? AppColors.primaryBrown
                                : AppColors.cardFill,
                            borderRadius: BorderRadius.circular(18),
                            border: m.isUser
                                ? null
                                : Border.all(color: AppColors.borderBrown),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.text,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.4,
                                  color: m.isUser
                                      ? Colors.white
                                      : AppColors.darkBrown,
                                ),
                              ),
                              if (m.routeSummary != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.softFill,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.borderBrown,
                                    ),
                                  ),
                                  child: Text(
                                    m.routeSummary!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.darkBrown,
                                    ),
                                  ),
                                ),
                              ],
                              if (m.recommendedPlace != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.background,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.borderBrown,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 48,
                                        height: 48,
                                        child: CulturalPlaceImage(
                                          place: m.recommendedPlace!,
                                          height: 48,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              m.recommendedPlace!.name(s.isEn),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.darkBrown,
                                              ),
                                            ),
                                            Text(
                                              s.metersLabel(
                                                appController.distanceForPlace(
                                                  m.recommendedPlace!,
                                                ),
                                              ),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: AppColors.mutedBrown,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          Navigator.of(context).pop();
                                          widget.onOpenPlace(
                                            m.recommendedPlace!,
                                          );
                                        },
                                        child: Text(
                                          s.aiInspectPlace,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primaryBrown,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    children: quickPrompts.map((promptText) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => _sendMessage(promptText),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.softFill,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.borderBrown),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              promptText,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.darkBrown,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  color: AppColors.cardFill,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _msgController,
                          onSubmitted: _sendMessage,
                          style: const TextStyle(
                            color: AppColors.darkBrown,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: s.aiChatInputHint,
                            hintStyle: TextStyle(
                              color: AppColors.mutedBrown.withValues(alpha: 0.78),
                              fontSize: 13,
                            ),
                            filled: true,
                            fillColor: AppColors.background,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: const BorderSide(
                                color: AppColors.borderBrown,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: const BorderSide(
                                color: AppColors.primaryBrown,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primaryBrown,
                        child: IconButton(
                          icon: const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 19,
                          ),
                          onPressed: () => _sendMessage(_msgController.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// ANA UYGULAMA KABUĞU (4 ANA SAYFA: Ana Sayfa | Keşfet | Kaydedilenler | Profil)
class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;
  String _homeCategoryKey = 'all';
  String _homeSearchQuery = '';
  final TextEditingController _homeSearchController = TextEditingController();

  String _exploreCategoryKey = 'all';
  String _exploreSearchQuery = '';
  final TextEditingController _exploreSearchController = TextEditingController();

  @override
  void dispose() {
    _homeSearchController.dispose();
    _exploreSearchController.dispose();
    super.dispose();
  }

  void _toggleSavedWithToast(CulturalPlace place) {
    final s = AppStrings(appController.languageCode);
    final wasSaved = appController.isSaved(place.id);
    appController.toggleSaved(place.id);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wasSaved
              ? s.unsavedToast(place.name(s.isEn))
              : s.savedToast(place.name(s.isEn)),
        ),
        duration: const Duration(milliseconds: 900),
      ),
    );
  }

  Widget _buildSaveBoxButton(CulturalPlace place, {double size = 34}) {
    final saved = appController.isSaved(place.id);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleSavedWithToast(place),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: saved ? AppColors.savedBlack : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: saved ? AppColors.savedBlack : AppColors.borderBrown,
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(
          saved ? Icons.bookmark : Icons.bookmark_border,
          size: size * 0.52,
          color: saved ? Colors.white : AppColors.darkBrown,
        ),
      ),
    );
  }

  void _openEditDiscoverySheet() {
    final s = AppStrings(appController.languageCode);
    bool tempIsWalking = appController.isWalking;
    int tempWalkMinutes = appController.walkMaxMinutes;
    int tempDriveMinutes = appController.driveMaxMinutes;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardFill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetContext, setModalState) {
            final currentMins =
                tempIsWalking ? tempWalkMinutes : tempDriveMinutes;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.editDiscoveryDialogTitle,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.darkBrown,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close,
                          color: AppColors.darkBrown,
                        ),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _ModeButton(
                          icon: Icons.directions_walk_rounded,
                          label:
                              '${s.walkingLabel} (${s.minutesLabel(tempWalkMinutes)})',
                          selected: tempIsWalking,
                          onTap: () =>
                              setModalState(() => tempIsWalking = true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ModeButton(
                          icon: Icons.directions_car_outlined,
                          label:
                              '${s.drivingLabel} (${s.minutesLabel(tempDriveMinutes)})',
                          selected: !tempIsWalking,
                          onTap: () =>
                              setModalState(() => tempIsWalking = false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [5, 10, 15, 30, 60].map((mins) {
                      final selected = currentMins == mins;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: _ChoicePill(
                            label: s.minutesLabel(mins),
                            selected: selected,
                            onTap: () => setModalState(() {
                              if (tempIsWalking) {
                                tempWalkMinutes = mins;
                              } else {
                                tempDriveMinutes = mins;
                              }
                            }),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () {
                        appController.updatePref(() {
                          appController.isWalking = tempIsWalking;
                          appController.walkMaxMinutes = tempWalkMinutes;
                          appController.driveMaxMinutes = tempDriveMinutes;
                        });
                        Navigator.of(ctx).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBrown,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        s.applyLabel,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openNotificationsSheet() {
    final s = AppStrings(appController.languageCode);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardFill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.notificationsTitle,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.darkBrown,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.darkBrown),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: kNotifications.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final item = kNotifications[idx];
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.borderBrown),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title(s.isEn),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.darkBrown,
                                  ),
                                ),
                              ),
                              Text(
                                item.time(s.isEn),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.mutedBrown,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.message(s.isEn),
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: AppColors.darkBrown,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openPlaceDetail(CulturalPlace place) {
    appController.recordVisited(place.id);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaceDetailScreen(place: place),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final s = AppStrings(appController.languageCode);

        final tabs = [
          _buildHomeTab(s),
          _buildExploreTab(s),
          _buildSavedTab(s),
          _buildProfileTab(s),
        ];

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _selectedIndex != 0) {
              setState(() => _selectedIndex = 0);
            }
          },
          child: Scaffold(
            body: SafeArea(child: tabs[_selectedIndex]),
            bottomNavigationBar: Container(
              decoration: const BoxDecoration(
                color: AppColors.cardFill,
                border: Border(top: BorderSide(color: AppColors.borderBrown)),
              ),
              child: BottomNavigationBar(
                currentIndex: _selectedIndex,
                onTap: (i) => setState(() => _selectedIndex = i),
                backgroundColor: AppColors.cardFill,
                selectedItemColor: AppColors.primaryBrown,
                unselectedItemColor: AppColors.mutedBrown,
                type: BottomNavigationBarType.fixed,
                selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
                unselectedLabelStyle: const TextStyle(fontSize: 11.5),
                items: [
                  BottomNavigationBarItem(
                    icon: const Icon(Icons.home_outlined),
                    activeIcon: const Icon(Icons.home_rounded),
                    label: s.tabHome,
                  ),
                  BottomNavigationBarItem(
                    icon: const Icon(Icons.explore_outlined),
                    activeIcon: const Icon(Icons.explore_rounded),
                    label: s.tabExplore,
                  ),
                  BottomNavigationBarItem(
                    icon: const Icon(Icons.bookmark_border_rounded),
                    activeIcon: const Icon(Icons.bookmark_rounded),
                    label: s.tabSaved,
                  ),
                  BottomNavigationBarItem(
                    icon: const Icon(Icons.person_outline_rounded),
                    activeIcon: const Icon(Icons.person_rounded),
                    label: s.tabProfile,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// SEKME 1: ANA SAYFA
  Widget _buildHomeTab(AppStrings s) {
    final searchQuery = _homeSearchQuery.trim().toLowerCase();
    final isSearching = searchQuery.isNotEmpty;

    final searchResults = isSearching
        ? kPlaces.where((place) {
            return place.nameTr.toLowerCase().contains(searchQuery) ||
                place.nameEn.toLowerCase().contains(searchQuery) ||
                place.districtTr.toLowerCase().contains(searchQuery) ||
                place.districtEn.toLowerCase().contains(searchQuery) ||
                s.categoryLabel(place.categoryKey)
                    .toLowerCase()
                    .contains(searchQuery);
          }).toList()
        : <CulturalPlace>[];

    final isLive = appController.locationMode == LocationMode.live;

    // Seçili koordinata göre her yerin mesafesini ve süresini hesapla, yakınlığa göre sırala
    final nearbyBase = kPlaces.where((place) {
      final walkEta = appController.walkMinutesForPlace(place);
      final driveEta = appController.driveMinutesForPlace(place);
      if (appController.isWalking) {
        return place.canWalk && walkEta <= appController.walkMaxMinutes;
      } else {
        return place.canDrive && driveEta <= appController.driveMaxMinutes;
      }
    }).toList()
      ..sort(
        (a, b) => appController
            .distanceForPlace(a)
            .compareTo(appController.distanceForPlace(b)),
      );

    final filteredNearbyPlaces = nearbyBase.where((place) {
      return _homeCategoryKey == 'all' || place.categoryKey == _homeCategoryKey;
    }).toList();

    final featured = kPlaces.firstWhere(
      (p) => p.id == 'pera_muzesi',
      orElse: () => kPlaces.first,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CulNearLogo(size: 38),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.appName,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                      height: 1.05,
                    ),
                  ),
                  Text(
                    s.tagline,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                onPressed: _openNotificationsSheet,
                icon: const Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.darkBrown,
                  size: 25,
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => _selectedIndex = 3),
                child: CircleAvatar(
                  radius: 17,
                  backgroundColor: AppColors.primaryBrown,
                  child: Text(
                    appController.userName.isNotEmpty
                        ? appController.userName[0].toUpperCase()
                        : 'N',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            s.greeting(appController.userName),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.darkBrown,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s.homeSubtitle,
            style: const TextStyle(fontSize: 13.5, color: AppColors.mutedBrown),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _homeSearchController,
            onChanged: (v) => setState(() => _homeSearchQuery = v),
            style: const TextStyle(color: AppColors.darkBrown, fontSize: 14),
            decoration: InputDecoration(
              hintText: s.searchHint,
              hintStyle: TextStyle(
                color: AppColors.mutedBrown.withValues(alpha: 0.78),
                fontSize: 13.5,
              ),
              prefixIcon: const Icon(Icons.search, color: AppColors.mutedBrown),
              suffixIcon: isSearching
                  ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.mutedBrown,
                        size: 18,
                      ),
                      onPressed: () {
                        _homeSearchController.clear();
                        setState(() => _homeSearchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: AppColors.cardFill,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(color: AppColors.borderBrown),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(color: AppColors.primaryBrown),
              ),
            ),
          ),
          if (isSearching) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.cardFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.borderBrown),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.searchResultsTitle} (${searchResults.length})',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (searchResults.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        s.noSearchResults,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.mutedBrown,
                        ),
                      ),
                    )
                  else
                    ...searchResults.take(6).map((place) {
                      final eta = s.travelEta(place, respectPreference: true);
                      return InkWell(
                        onTap: () => _openPlaceDetail(place),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.borderBrown),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 52,
                                height: 52,
                                child: CulturalPlaceImage(
                                  place: place,
                                  height: 52,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      place.name(s.isEn),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.darkBrown,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${place.district(s.isEn)} • ${s.categoryLabel(place.categoryKey)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.mutedBrown,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      eta,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryBrown,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.primaryBrown,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),

          /// KONUM KARTI: Sağ üstte yenile yanında küçük "Demo" menüsü; "Canlı GPS" etiketi yok; altta sadece "Canlı Konum"
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardFill,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderBrown),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.softFill,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        isLive
                            ? Icons.gps_fixed_rounded
                            : Icons.location_on_rounded,
                        color: AppColors.primaryBrown,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.currentLocationLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.mutedBrown,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            appController.currentLocationDisplay(s.isEn),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.darkBrown,
                            ),
                          ),
                          Text(
                            appController.currentCoordinatesDisplay(s.isEn),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.mutedBrown,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isLive)
                      IconButton(
                        tooltip: s.refreshLiveLabel,
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(6),
                        onPressed: () => appController.refreshLiveLocation(),
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: AppColors.primaryBrown,
                          size: 20,
                        ),
                      ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      color: AppColors.cardFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: AppColors.borderBrown),
                      ),
                      onSelected: (value) {
                        if (value == 'demo_sultanahmet') {
                          appController.selectDemoSultanahmetLocation();
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem<String>(
                          value: 'demo_sultanahmet',
                          child: Row(
                            children: [
                              Icon(
                                !isLive
                                    ? Icons.check_circle_rounded
                                    : Icons.location_city_rounded,
                                size: 17,
                                color: AppColors.primaryBrown,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                s.demoSultanahmetModeLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.darkBrown,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: !isLive
                              ? AppColors.primaryBrown
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: !isLive
                                ? AppColors.primaryBrown
                                : AppColors.borderBrown,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              s.demoMenuButtonLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: !isLive
                                    ? Colors.white
                                    : AppColors.mutedBrown,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.arrow_drop_down_rounded,
                              size: 16,
                              color: !isLive
                                  ? Colors.white
                                  : AppColors.mutedBrown,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: _ChoicePill(
                    label: s.liveLocationModeLabel,
                    selected: isLive,
                    onTap: () => appController.selectLiveLocation(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          /// YAKININDAKİ KEŞİFLER + DÜZENLE
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          s.nearbyDiscoveriesTitle,
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.darkBrown,
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: _openEditDiscoverySheet,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.edit_outlined,
                                  size: 13.5,
                                  color: AppColors.primaryBrown,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  s.editLabel,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryBrown,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      s.nearbyDiscoveriesSub,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.mutedBrown,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => _selectedIndex = 1),
                child: Text(
                  s.seeAll,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBrown,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _DistanceRadioCard(
                  icon: Icons.directions_walk_rounded,
                  modeLabel: s.walkingLabel,
                  durationText: s.minutesLabel(appController.walkMaxMinutes),
                  selected: appController.isWalking,
                  activeColor: AppColors.accentGreen,
                  activeFill: AppColors.softGreenFill,
                  onTap: () =>
                      setState(() => appController.updatePref(() => appController.isWalking = true)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DistanceRadioCard(
                  icon: Icons.directions_car_rounded,
                  modeLabel: s.drivingLabel,
                  durationText: s.minutesLabel(appController.driveMaxMinutes),
                  selected: !appController.isWalking,
                  activeColor: AppColors.primaryBrown,
                  activeFill: AppColors.softFill,
                  onTap: () =>
                      setState(() => appController.updatePref(() => appController.isWalking = false)),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _openEditDiscoverySheet,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderBrown),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 17,
                        color: AppColors.primaryBrown,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.editLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrown,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          /// KATEGORİ GRUPLANDIRMASI: "Yürüyerek / Arabayla" alanının hemen altında
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                'all',
                'museums',
                'palaces',
                'historic',
                'heritage',
                'art',
                'nature',
              ].map((catKey) {
                final selected = _homeCategoryKey == catKey;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s.categoryLabel(catKey)),
                    selected: selected,
                    selectedColor: AppColors.primaryBrown,
                    backgroundColor: AppColors.cardFill,
                    side: BorderSide(
                      color: selected
                          ? AppColors.primaryBrown
                          : AppColors.borderBrown,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : AppColors.darkBrown,
                    ),
                    onSelected: (_) =>
                        setState(() => _homeCategoryKey = catKey),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          if (filteredNearbyPlaces.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.cardFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.borderBrown),
              ),
              child: Text(
                s.noNearbyInDuration,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AppColors.mutedBrown,
                ),
              ),
            )
          else
            SizedBox(
              height: 215,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filteredNearbyPlaces.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, idx) {
                  final place = filteredNearbyPlaces[idx];
                  final distMeters = appController.distanceForPlace(place);
                  final eta = s.travelEta(place, respectPreference: true);
                  return GestureDetector(
                    onTap: () => _openPlaceDetail(place),
                    child: Container(
                      width: 170,
                      decoration: BoxDecoration(
                        color: AppColors.cardFill,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.borderBrown),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              CulturalPlaceImage(
                                place: place,
                                height: 114,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(17),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: _buildSaveBoxButton(place),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  place.name(s.isEn),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.darkBrown,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  s.categoryLabel(place.categoryKey),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.mutedBrown,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$eta • ${s.metersLabel(distMeters)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryBrown,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 18),

          /// BUGÜNÜN KEŞFİ (Pera Müzesi)
          Container(
            decoration: BoxDecoration(
              color: AppColors.cardFill,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.borderBrown),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CulturalPlaceImage(
                  place: featured,
                  height: 132,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(19),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.todayDiscoveryBadge,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryBrown,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        featured.name(s.isEn),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${s.metersLabel(appController.distanceForPlace(featured))} • ${s.travelEta(featured)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accentGreen,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        featured.description(s.isEn),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: AppColors.mutedBrown,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: ElevatedButton(
                          onPressed: () => _openPlaceDetail(featured),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBrown,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            s.inspectDiscovery,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// SEKME 2: KEŞFET ("İstanbul'u Keşfet" + CulNear Kültür Asistanı)
  Widget _buildExploreTab(AppStrings s) {
    final query = _exploreSearchQuery.trim().toLowerCase();

    final filtered = kPlaces.where((place) {
      final matchesCategory = _exploreCategoryKey == 'all' ||
          place.categoryKey == _exploreCategoryKey;
      final matchesQuery = query.isEmpty ||
          place.nameTr.toLowerCase().contains(query) ||
          place.nameEn.toLowerCase().contains(query) ||
          place.districtTr.toLowerCase().contains(query) ||
          place.districtEn.toLowerCase().contains(query) ||
          s.categoryLabel(place.categoryKey).toLowerCase().contains(query);
      return matchesCategory && matchesQuery;
    }).toList();

    final rows = <List<CulturalPlace>>[];
    for (var i = 0; i < filtered.length; i += 2) {
      rows.add(
        i + 1 < filtered.length
            ? [filtered[i], filtered[i + 1]]
            : [filtered[i]],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.exploreHeaderTitle,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.exploreHeaderSubtitle,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AiChatScreen(onOpenPlace: _openPlaceDetail),
                  ),
                );
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
              label: Text(
                s.aiAssistantTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBrown,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _exploreSearchController,
          onChanged: (val) => setState(() => _exploreSearchQuery = val),
          style: const TextStyle(color: AppColors.darkBrown, fontSize: 14),
          decoration: InputDecoration(
            hintText: s.exploreSearchHint,
            hintStyle: TextStyle(
              color: AppColors.mutedBrown.withValues(alpha: 0.78),
              fontSize: 13,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: AppColors.primaryBrown,
            ),
            suffixIcon: _exploreSearchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.mutedBrown,
                      size: 18,
                    ),
                    onPressed: () {
                      _exploreSearchController.clear();
                      setState(() => _exploreSearchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: AppColors.cardFill,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(color: AppColors.borderBrown),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(
                color: AppColors.primaryBrown,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              'all',
              'museums',
              'palaces',
              'historic',
              'heritage',
              'art',
              'nature',
            ].map((catKey) {
              final selected = _exploreCategoryKey == catKey;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _exploreCategoryKey = catKey),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color:
                          selected ? AppColors.primaryBrown : AppColors.cardFill,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: selected
                            ? AppColors.primaryBrown
                            : AppColors.borderBrown,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      s.categoryLabel(catKey),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppColors.darkBrown,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          s.popularStopsTitle,
          style: const TextStyle(
            fontSize: 17.5,
            fontWeight: FontWeight.w800,
            color: AppColors.darkBrown,
          ),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.cardFill,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderBrown),
            ),
            child: Text(
              s.noExploreResults,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.mutedBrown,
              ),
            ),
          )
        else
          ...rows.map((pair) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildExploreGridCard(pair[0], s)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: pair.length > 1
                        ? _buildExploreGridCard(pair[1], s)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildExploreGridCard(CulturalPlace place, AppStrings s) {
    return GestureDetector(
      onTap: () => _openPlaceDetail(place),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardFill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.borderBrown),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                CulturalPlaceImage(
                  place: place,
                  height: 124,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(17),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: _buildSaveBoxButton(place, size: 32),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 10, 11, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name(s.isEn),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    place.district(s.isEn),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.categoryLabel(place.categoryKey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryBrown,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// SEKME 3: KAYDEDİLENLER
  Widget _buildSavedTab(AppStrings s) {
    final savedPlaces =
        kPlaces.where((p) => appController.isSaved(p.id)).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.tabSaved,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.darkBrown,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.softFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderBrown),
              ),
              child: Text(
                s.savedCountText(savedPlaces.length),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryBrown,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          s.savedSubtitle,
          style: const TextStyle(fontSize: 13, color: AppColors.mutedBrown),
        ),
        const SizedBox(height: 16),
        if (savedPlaces.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.cardFill,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderBrown),
            ),
            child: Text(
              s.noSavedEmpty,
              style: const TextStyle(
                color: AppColors.mutedBrown,
                fontSize: 13.5,
              ),
              textAlign: TextAlign.center,
            ),
          )
        else
          ...savedPlaces.map((place) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.cardFill,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.borderBrown),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.all(10),
                onTap: () => _openPlaceDetail(place),
                leading: SizedBox(
                  width: 60,
                  height: 60,
                  child: CulturalPlaceImage(
                    place: place,
                    height: 60,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                title: Text(
                  place.name(s.isEn),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkBrown,
                  ),
                ),
                subtitle: Text(
                  '${s.categoryLabel(place.categoryKey)} • ${s.metersLabel(appController.distanceForPlace(place))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.mutedBrown,
                  ),
                ),
                trailing: _buildSaveBoxButton(place),
              ),
            );
          }),
      ],
    );
  }

  /// SEKME 4: PROFİL
  Widget _buildProfileTab(AppStrings s) {
    final savedCount = appController.savedIds.length;
    final historyList = appController.historyEntries;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.tabProfile,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.darkBrown,
            ),
          ),
          const SizedBox(height: 14),
          _SectionCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: AppColors.primaryBrown,
                  child: Text(
                    appController.userName.isNotEmpty
                        ? appController.userName[0].toUpperCase()
                        : 'N',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appController.userName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      Text(
                        appController.userEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.mutedBrown,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appController.currentLocationDisplay(s.isEn),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryBrown,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _SectionCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.settings_outlined,
                color: AppColors.primaryBrown,
              ),
              title: Text(
                s.settingsTitle,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.darkBrown,
                ),
              ),
              subtitle: Text(
                s.settingsSubtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.mutedBrown,
                ),
              ),
              trailing: const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: AppColors.primaryBrown,
              ),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const SettingsDetailScreen(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          _SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      color: AppColors.primaryBrown,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.historySectionTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _selectedIndex = 2),
                      child: Text(
                        s.savedCountText(savedCount),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBrown,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  s.historySectionSub,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.mutedBrown,
                  ),
                ),
                const SizedBox(height: 12),
                if (historyList.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      s.noHistoryEmpty,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.mutedBrown,
                      ),
                    ),
                  )
                else ...[
                  ...historyList.take(4).map((entry) {
                    final place = kPlaces.firstWhere(
                      (p) => p.id == entry.placeId,
                      orElse: () => kPlaces.first,
                    );
                    return InkWell(
                      onTap: () => _openPlaceDetail(place),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderBrown),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: CulturalPlaceImage(
                                place: place,
                                height: 44,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    place.name(s.isEn),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.darkBrown,
                                    ),
                                  ),
                                  Text(
                                    '${place.district(s.isEn)} • ${entry.visitedAtLabel(s.isEn)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.mutedBrown,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.primaryBrown,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => appController.clearHistory(),
                      child: Text(
                        s.clearHistoryLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.mutedBrown,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: () {
                appController.signOutSession();
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              },
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(s.logOut),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryBrown,
                side: const BorderSide(color: AppColors.primaryBrown),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// AYARLAR ALT SAYFASI
class SettingsDetailScreen extends StatefulWidget {
  const SettingsDetailScreen({super.key});

  @override
  State<SettingsDetailScreen> createState() => _SettingsDetailScreenState();
}

class _SettingsDetailScreenState extends State<SettingsDetailScreen> {
  int _selectedMinutesForMode() => appController.isWalking
      ? appController.walkMaxMinutes
      : appController.driveMaxMinutes;

  void _setMinutesForMode(int mins) {
    appController.updatePref(() {
      if (appController.isWalking) {
        appController.walkMaxMinutes = mins;
      } else {
        appController.driveMaxMinutes = mins;
      }
    });
  }

  void _openChangePasswordDialog(AppStrings s) {
    final newPassCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardFill,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          s.changePasswordTitle,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.darkBrown,
            fontSize: 17,
          ),
        ),
        content: TextField(
          controller: newPassCtrl,
          obscureText: true,
          decoration: InputDecoration(
            hintText: s.passwordHint,
            filled: true,
            fillColor: AppColors.background,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.borderBrown),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primaryBrown),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              s.cancelLabel,
              style: const TextStyle(color: AppColors.mutedBrown),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    s.isEn ? 'Password updated.' : 'Şifren güncellendi.',
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBrown,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: Text(s.applyLabel),
          ),
        ],
      ),
    );
  }

  void _openDeleteAccountDialog(AppStrings s) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardFill,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          s.deleteAccountConfirmTitle,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.dangerRed,
            fontSize: 18,
          ),
        ),
        content: Text(
          s.deleteAccountConfirmMsg,
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.darkBrown,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              s.cancelLabel,
              style: const TextStyle(color: AppColors.mutedBrown),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              appController.deleteAccountSession();
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.dangerRed,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: Text(s.deleteConfirmLabel),
          ),
        ],
      ),
    );
  }

  void _openPrivacyPolicySheet(AppStrings s) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardFill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.privacyPolicyTitle,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkBrown,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppColors.darkBrown),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              s.isEn
                  ? 'CulNear uses your live location or Demo Location: Sultanahmet to filter nearby cultural spots, calculate walking/driving durations, and personalize notifications according to your quiet hours.'
                  : 'CulNear, yakındaki kültürel noktaları listelemek, yürüme/araç sürelerini hesaplamak ve sessiz saatlerine uygun bildirimler sunmak için Canlı Konum veya Demo Konumu: Sultanahmet bilgisini kullanır.',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppColors.darkBrown,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final s = AppStrings(appController.languageCode);
        final currentModeMins = _selectedMinutesForMode();

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.background,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: AppColors.darkBrown,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              s.settingsTitle,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.darkBrown,
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.notificationSettingsSection,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _SwitchTile(
                        icon: Icons.notifications_active_outlined,
                        title: s.culturalNotifTitle,
                        subtitle: s.culturalNotifSub,
                        value: appController.culturalNotifications,
                        onChanged: (v) => appController.updatePref(
                          () => appController.culturalNotifications = v,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _SwitchTile(
                        icon: Icons.my_location_rounded,
                        title: s.locationTrackingTitle,
                        subtitle: s.locationTrackingSub,
                        value: appController.locationTracking,
                        onChanged: (v) => appController.updatePref(
                          () => appController.locationTracking = v,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _SwitchTile(
                        icon: Icons.nightlight_round,
                        title: s.quietHoursTitle,
                        subtitle: s.quietHoursSub,
                        value: appController.quietHours,
                        onChanged: (v) => appController.updatePref(
                          () => appController.quietHours = v,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.proximityQuestion,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [250, 500, 1000, 2000].map((m) {
                          final selected =
                              appController.notificationRadiusMeters == m;
                          final label = m >= 1000 ? '${m ~/ 1000} km' : '$m m';
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _ChoicePill(
                                label: label,
                                selected: selected,
                                onTap: () => appController.updatePref(
                                  () => appController.notificationRadiusMeters =
                                      m,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.notifFrequencyLabel,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          ('Sakin', s.freqCalm),
                          ('Dengeli', s.freqBalanced),
                          ('Aktif', s.freqActive),
                        ].map((pair) {
                          final selected =
                              appController.notificationFrequency == pair.$1;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _ChoicePill(
                                label: pair.$2,
                                selected: selected,
                                onTap: () => appController.updatePref(
                                  () => appController.notificationFrequency =
                                      pair.$1,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.dwellTimeQuestion,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: ['15 dk', '30 dk', '1 saat', '2 saat'].map((t) {
                          final selected = appController.waitDuration == t;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _ChoicePill(
                                label: t,
                                selected: selected,
                                onTap: () => appController.updatePref(
                                  () => appController.waitDuration = t,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.discoveryDistanceLabel,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _ModeButton(
                              icon: Icons.directions_walk_rounded,
                              label:
                                  '${s.walkingLabel} (${s.minutesLabel(appController.walkMaxMinutes)})',
                              selected: appController.isWalking,
                              onTap: () => appController.updatePref(
                                () => appController.isWalking = true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _ModeButton(
                              icon: Icons.directions_car_outlined,
                              label:
                                  '${s.drivingLabel} (${s.minutesLabel(appController.driveMaxMinutes)})',
                              selected: !appController.isWalking,
                              onTap: () => appController.updatePref(
                                () => appController.isWalking = false,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [5, 10, 15, 30, 60].map((mins) {
                          final selected = currentModeMins == mins;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: _ChoicePill(
                                label: s.minutesLabel(mins),
                                selected: selected,
                                onTap: () => _setMinutesForMode(mins),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.accountSecuritySection,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ActionRowTile(
                        icon: Icons.lock_reset_rounded,
                        title: s.changePasswordTitle,
                        subtitle: s.changePasswordSub,
                        onTap: () => _openChangePasswordDialog(s),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderBrown),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.mark_email_read_outlined,
                              color: AppColors.primaryBrown,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.emailVerificationTitle,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.darkBrown,
                                    ),
                                  ),
                                  Text(
                                    s.emailVerificationSub(
                                      appController.isEmailVerified,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.mutedBrown,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            appController.isEmailVerified
                                ? Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.softGreenFill,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      s.verifiedBadge,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.accentGreen,
                                      ),
                                    ),
                                  )
                                : TextButton(
                                    onPressed: () {
                                      appController.updatePref(
                                        () =>
                                            appController.isEmailVerified = true,
                                      );
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            s.isEn
                                                ? 'Verification email sent and verified.'
                                                : 'Doğrulama bağlantısı gönderildi ve e-posta doğrulandı.',
                                          ),
                                        ),
                                      );
                                    },
                                    child: Text(
                                      s.verifyNowBadge,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryBrown,
                                      ),
                                    ),
                                  ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => _openDeleteAccountDialog(s),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.softDangerFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.dangerRed.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.delete_forever_rounded,
                                color: AppColors.dangerRed,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.deleteAccountTitle,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.dangerRed,
                                      ),
                                    ),
                                    Text(
                                      s.deleteAccountSub,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.dangerRed,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.privacyPermissionsSection,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkBrown,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _SwitchTile(
                        icon: Icons.location_on_outlined,
                        title: s.locationPermissionTitle,
                        subtitle: s.locationPermissionSub,
                        value: appController.locationPermissionGranted,
                        onChanged: (v) => appController.updatePref(() {
                          appController.locationPermissionGranted = v;
                          if (!v) {
                            appController.locationMode =
                                LocationMode.demoSultanahmet;
                          }
                        }),
                      ),
                      const SizedBox(height: 8),
                      _SwitchTile(
                        icon: Icons.notifications_none_rounded,
                        title: s.notificationPermissionTitle,
                        subtitle: s.notificationPermissionSub,
                        value: appController.notificationPermissionGranted,
                        onChanged: (v) => appController.updatePref(() {
                          appController.notificationPermissionGranted = v;
                          if (!v) {
                            appController.culturalNotifications = false;
                          }
                        }),
                      ),
                      const SizedBox(height: 8),
                      _ActionRowTile(
                        icon: Icons.data_usage_rounded,
                        title: s.locationDataUsageTitle,
                        subtitle: s.locationDataUsageSub,
                        onTap: () => _openPrivacyPolicySheet(s),
                      ),
                      const SizedBox(height: 8),
                      _ActionRowTile(
                        icon: Icons.privacy_tip_outlined,
                        title: s.privacyPolicyTitle,
                        subtitle: s.privacyPolicySub,
                        onTap: () => _openPrivacyPolicySheet(s),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  child: Row(
                    children: [
                      const Icon(Icons.language, color: AppColors.primaryBrown),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.languageLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.darkBrown,
                          ),
                        ),
                      ),
                      DropdownButton<String>(
                        value: appController.languageCode,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
                          DropdownMenuItem(value: 'en', child: Text('English')),
                        ],
                        onChanged: (val) {
                          if (val != null && val != appController.languageCode) {
                            appController.setLanguage(val);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// KÜLTÜREL MEKÂN DETAY SAYFASI + BİLET YÖNLENDİRME ALANI
class PlaceDetailScreen extends StatelessWidget {
  const PlaceDetailScreen({super.key, required this.place});

  final CulturalPlace place;

  void _openTicketDialog(BuildContext context, AppStrings s) {
    final title = place.name(s.isEn);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardFill,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          s.ticketSheetTitle(title),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.darkBrown,
            fontSize: 17,
          ),
        ),
        content: Text(
          s.ticketSheetDesc(title),
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: AppColors.darkBrown,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              s.cancelLabel,
              style: const TextStyle(color: AppColors.mutedBrown),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).clearSnackBars();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(s.ticketOpenedMsg(title))),
              );
            },
            icon: const Icon(Icons.confirmation_number_outlined, size: 17),
            label: Text(s.openTicketPageBtn),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBrown,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appController,
      builder: (context, _) {
        final s = AppStrings(appController.languageCode);
        final isSaved = appController.isSaved(place.id);
        final distMeters = appController.distanceForPlace(place);
        final travelEta = s.travelEta(place);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.background,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: AppColors.darkBrown,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              place.name(s.isEn),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.darkBrown,
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CulturalPlaceImage(
                  place: place,
                  height: 225,
                  borderRadius: BorderRadius.circular(20),
                ),
                const SizedBox(height: 16),
                Text(
                  place.name(s.isEn),
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkBrown,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${place.district(s.isEn)} • ${s.categoryLabel(place.categoryKey)} • ${s.metersLabel(distMeters)} • ${travelEta}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryBrown,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  place.description(s.isEn),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppColors.darkBrown,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.cardFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderBrown),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        color: AppColors.primaryBrown,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${place.district(s.isEn)}, İstanbul',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkBrown,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).clearSnackBars();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  s.directionsMsg(
                                    place.name(s.isEn),
                                    travelEta,
                                  ),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.directions_rounded, size: 19),
                          label: Text(
                            s.getDirections,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBrown,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          final wasSaved = appController.isSaved(place.id);
                          appController.toggleSaved(place.id);
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                wasSaved
                                    ? s.unsavedToast(place.name(s.isEn))
                                    : s.savedToast(place.name(s.isEn)),
                              ),
                              duration: const Duration(milliseconds: 900),
                            ),
                          );
                        },
                        icon: Icon(
                          isSaved ? Icons.bookmark : Icons.bookmark_border,
                          size: 19,
                        ),
                        label: Text(
                          isSaved ? s.savedLabel : s.saveLabel,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              isSaved ? AppColors.savedBlack : Colors.white,
                          foregroundColor:
                              isSaved ? Colors.white : AppColors.darkBrown,
                          elevation: 0,
                          side: BorderSide(
                            color: isSaved
                                ? AppColors.savedBlack
                                : AppColors.borderBrown,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => _openTicketDialog(context, s),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softFill,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.primaryBrown),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.confirmation_number_outlined,
                          color: AppColors.primaryBrown,
                          size: 21,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.ticketLinkLabel,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.darkBrown,
                                ),
                              ),
                              Text(
                                s.ticketSubtitle,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.mutedBrown,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.open_in_new_rounded,
                          color: AppColors.primaryBrown,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// ORTAK YARDIMCI BİLEŞENLER
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderBrown),
      ),
      child: child,
    );
  }
}

class _ActionRowTile extends StatelessWidget {
  const _ActionRowTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderBrown),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primaryBrown, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.darkBrown,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.mutedBrown,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderBrown),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primaryBrown, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.darkBrown,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.mutedBrown,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeTrackColor: AppColors.primaryBrown,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryBrown : AppColors.background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primaryBrown : AppColors.borderBrown,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.darkBrown,
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryBrown : AppColors.background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primaryBrown : AppColors.borderBrown,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? Colors.white : AppColors.darkBrown,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.darkBrown,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DistanceRadioCard extends StatelessWidget {
  const _DistanceRadioCard({
    required this.icon,
    required this.modeLabel,
    required this.durationText,
    required this.selected,
    required this.activeColor,
    required this.activeFill,
    required this.onTap,
  });

  final IconData icon;
  final String modeLabel;
  final String durationText;
  final bool selected;
  final Color activeColor;
  final Color activeFill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? activeFill : AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? activeColor.withValues(alpha: 0.5)
                : AppColors.borderBrown,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? activeColor : AppColors.mutedBrown,
              size: 20,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    modeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.mutedBrown,
                    ),
                  ),
                  Text(
                    durationText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? activeColor : AppColors.darkBrown,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 17,
              color: selected ? AppColors.darkBrown : AppColors.mutedBrown,
            ),
          ],
        ),
      ),
    );
  }
}
