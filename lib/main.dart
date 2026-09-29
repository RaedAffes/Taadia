import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:ta3dia/l10n/app_localizations.dart';
import 'package:ta3dia/providers/app_state.dart';
import 'package:ta3dia/screens/admin_manage_taadia_screen.dart';
import 'package:ta3dia/screens/home_screen.dart';
import 'package:ta3dia/screens/login_screen.dart';

import 'package:ta3dia/services/auth_services.dart';
import 'package:ta3dia/services/code_lookup_service.dart';
import 'package:ta3dia/services/taadia_service.dart';
import 'package:ta3dia/services/evaluation_service.dart';
import 'package:ta3dia/services/feedback_service.dart';
import 'package:ta3dia/services/group_service.dart';
import 'package:ta3dia/services/connectivity_service.dart';
import 'package:ta3dia/services/offline_queue_service.dart';
import 'package:ta3dia/services/pexels_background_service.dart';
import 'package:ta3dia/services/quran_download_service.dart';
import 'package:ta3dia/services/quran_workmanager.dart';
import 'package:ta3dia/widgets/offline_observer.dart';

import 'firebase_options.dart';

/// A plain cross-fade for route changes.
///
/// The Material 3 default on Android is a zoom-forward transition: it keeps a
/// second copy of the incoming route alive and animates a scale transform over
/// it, while the outgoing route is still mounted and painting. Every screen in
/// this app sits on a full-bleed [TaadiaBackground] photo, so both copies get
/// re-rastered on every frame of the animation and navigation between any two
/// screens stutters.
///
/// A cross-fade is a plain opacity animation: one route is composited over the
/// other with no transform, so the already-rastered child layers are reused
/// and the transition stays on the raster thread. It is also shorter than the
/// Material default, which is what makes a tap feel like it landed immediately.
class _FadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // secondaryAnimation is the outgoing route's own exit animation. Keeping
    // it at 1.0 (instead of fading the old screen out underneath) means a
    // single route is on screen at a time after the transition completes.
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      ),
      child: child,
    );
  }
}

const PageTransitionsTheme _pageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: _FadePageTransitionsBuilder(),
    TargetPlatform.iOS: _FadePageTransitionsBuilder(),
    TargetPlatform.macOS: _FadePageTransitionsBuilder(),
    TargetPlatform.windows: _FadePageTransitionsBuilder(),
    TargetPlatform.linux: _FadePageTransitionsBuilder(),
  },
);

class NoOverscrollBehavior extends ScrollBehavior {
  const NoOverscrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(true);
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: 100 * 1024 * 1024,
  );
  runApp(MyApp());
  // Everything below is off the critical path to the first frame: it does
  // blocking disk IO (listing + gzip recompressing cached Quran pages) and
  // queues hundreds of HTTP requests.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    PexelsBackgroundService.instance.init();
    final quranService = QuranDownloadService.instance;
    await quranService.init();
    quranService.startBackgroundDownload();
    if (!kIsWeb) {
      initQuranWorkManager();
    }
  });
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _AppBody();
  }
}

class _AppBody extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context) => AuthService()),
        ChangeNotifierProvider(create: (context) => ConnectivityService()),
        ChangeNotifierProvider(
          create: (context) => CodeLookupService(
            Provider.of<ConnectivityService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final service = OfflineQueueService(
              Provider.of<ConnectivityService>(context, listen: false),
              Provider.of<CodeLookupService>(context, listen: false),
            );
            Provider.of<CodeLookupService>(context, listen: false).onCodeResolved =
                () => service.processQueue();
            return service;
          },
        ),
        ChangeNotifierProvider(
          create: (context) => TaadiaService(
            Provider.of<ConnectivityService>(context, listen: false),
            Provider.of<OfflineQueueService>(context, listen: false),
            Provider.of<CodeLookupService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => EvaluationService(
            Provider.of<ConnectivityService>(context, listen: false),
            Provider.of<OfflineQueueService>(context, listen: false),
            Provider.of<CodeLookupService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => FeedbackService(
            Provider.of<ConnectivityService>(context, listen: false),
            Provider.of<OfflineQueueService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => GroupService(
            Provider.of<ConnectivityService>(context, listen: false),
            Provider.of<OfflineQueueService>(context, listen: false),
          ),
        ),
        ChangeNotifierProvider(create: (context) => AppState()),
      ],
      child: Selector<AppState, _AppSettings>(
        selector: (_, state) => _AppSettings(state.themeMode, state.locale),
        builder: (context, settings, _) => MaterialApp(
            title: 'Taadia',
            scrollBehavior: const NoOverscrollBehavior(),
            debugShowCheckedModeBanner: false,
            themeMode: settings.themeMode,
            theme: _lightTheme,
            darkTheme: _darkTheme,
            locale: settings.locale,
            builder: (context, child) {
              // Gives the background service a context so it can precache the
              // decoded background before the first route is pushed.
              PexelsBackgroundService.instance.attachContext(context);
              return OfflineObserver(child: child!);
            },
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          home: AuthWrapper(),
        ),
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final FirebaseAnalytics analytics = FirebaseAnalytics.instance;
  String? _trackedUid;
  bool? _trackedIsAdmin;

  // Cached: calling authStateChanges() inside build() created a brand new
  // stream on every AuthService notification, cancelling and re-subscribing.
  final Stream<User?> _authStream = FirebaseAuth.instance.authStateChanges();

  void _trackSession(User user, bool isAdmin) {
    if (_trackedUid == user.uid && _trackedIsAdmin == isAdmin) return;
    _trackedUid = user.uid;
    _trackedIsAdmin = isAdmin;
    if (isAdmin) {
      analytics.setUserId(id: user.uid);
      analytics.logEvent(name: 'admin_access', parameters: {
        'user_id': user.uid,
      });
    } else {
      analytics.setUserId(id: user.uid);
      analytics.logEvent(name: 'user_access', parameters: {
        'user_id': user.uid,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.select<AuthService, _AuthGate>(
      (a) => _AuthGate(a.appUser != null, a.isAdmin),
    );
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoading();
        }

        final user = snapshot.data;
        if (user == null) {
          _trackedUid = null;
          _trackedIsAdmin = null;
          return LoginScreen();
        }

        if (!authState.hasProfile) {
          return _buildLoading();
        }

        _trackSession(user, authState.isAdmin);

        return authState.isAdmin
            ? AdminManageTaadiaScreen()
            : HomeScreen();
      },
    );
  }

  Widget _buildLoading() {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F0EB),
      body: ValueListenableBuilder<String?>(
        valueListenable: PexelsBackgroundService.instance.imageUrlNotifier,
        builder: (context, pexelsUrl, _) {
          return Stack(
            children: [
              if (pexelsUrl != null)
                Positioned.fill(
                  child: Image.network(
                    pexelsUrl,
                    fit: BoxFit.cover,
                    cacheWidth: (MediaQuery.sizeOf(context).width *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                  ),
                ),
              if (pexelsUrl != null)
                Positioned.fill(
                  child: Container(color: const Color(0xFFF5F0EB).withValues(alpha: 0.75)),
                ),
              const Center(
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF8B7D6B)),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AuthGate {
  final bool hasProfile;
  final bool isAdmin;

  const _AuthGate(this.hasProfile, this.isAdmin);

  @override
  bool operator ==(Object other) =>
      other is _AuthGate &&
      other.hasProfile == hasProfile &&
      other.isAdmin == isAdmin;

  @override
  int get hashCode => Object.hash(hasProfile, isAdmin);
}

class _AppSettings {
  final ThemeMode themeMode;
  final Locale locale;

  const _AppSettings(this.themeMode, this.locale);

  @override
  bool operator ==(Object other) =>
      other is _AppSettings &&
      other.themeMode == themeMode &&
      other.locale == locale;

  @override
  int get hashCode => Object.hash(themeMode, locale);
}

final ThemeData _lightTheme = ThemeData(
  useMaterial3: true,
  pageTransitionsTheme: _pageTransitionsTheme,
  colorScheme: const ColorScheme.light(
    primary: Color(0xFF8B7D6B),
    secondary: Color(0xFFA0937D),
    surface: Color(0xFFF5F0EB),
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onSurface: Color(0xFF3E3A36),
  ),
  scaffoldBackgroundColor: const Color(0xFFF5F0EB),
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.white,
    foregroundColor: Color(0xFF3E3A36),
    elevation: 0.5,
    centerTitle: true,
  ),
  cardTheme: CardThemeData(
    color: Colors.white,
    elevation: 1,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    ),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFF8B7D6B),
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
    ),
    filled: true,
    fillColor: const Color(0xFFFAFAF7),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: Color(0xFF8B7D6B),
    foregroundColor: Colors.white,
  ),
  dividerTheme: const DividerThemeData(color: Color(0xFFE8E3DD)),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    ),
    elevation: 4,
  ),
);

final ThemeData _darkTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  pageTransitionsTheme: _pageTransitionsTheme,
  colorScheme: const ColorScheme.dark(
    primary: Color(0xFFA0937D),
    secondary: Color(0xFF8B7D6B),
    surface: Color(0xFF4A443E),
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onSurface: Color(0xFFF0EBE6),
  ),
  scaffoldBackgroundColor: const Color(0xFF3E3A36),
  appBarTheme: const AppBarTheme(
    backgroundColor: Color(0xFF4A443E),
    foregroundColor: Color(0xFFF0EBE6),
    elevation: 0.5,
    centerTitle: true,
  ),
  cardTheme: CardThemeData(
    color: const Color(0xFF4A443E),
    elevation: 1,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    ),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFFA0937D),
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
    ),
    filled: true,
    fillColor: Colors.white,
    labelStyle: const TextStyle(color: Color(0xFF6B5D4F)),
    hintStyle: const TextStyle(color: Color(0xFFA0937D)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  ),
  textSelectionTheme: const TextSelectionThemeData(
    cursorColor: Color(0xFF8B7D6B),
  ),
  textTheme: const TextTheme(
    bodyLarge: TextStyle(color: Color(0xFF3E3A36)),
    bodyMedium: TextStyle(color: Color(0xFF3E3A36)),
    labelLarge: TextStyle(color: Color(0xFF6B5D4F)),
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: Color(0xFFA0937D),
    foregroundColor: Colors.white,
  ),
  dividerTheme: const DividerThemeData(color: Color(0xFF5A544E)),
  drawerTheme: const DrawerThemeData(backgroundColor: Color(0xFF4A443E)),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    ),
    elevation: 4,
  ),
);