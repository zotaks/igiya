import 'package:flutter/material.dart';

import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/quests_screen.dart';
import 'screens/splash_screen.dart';
import 'services/performance_watch.dart';
import 'services/services.dart';
import 'theme/app_theme.dart';
import 'widgets/click_sounds.dart';
import 'widgets/game_widgets.dart';
import 'widgets/owl_guide.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Services.init();
  if (Services.session.admin == null && Services.session.isLoggedIn) Services.heartbeat.start();
  runApp(const IgiyaApp());
  PerformanceWatch.start(Services.settings); // basic tablets: animations and decorations off
}

class IgiyaApp extends StatefulWidget {
  const IgiyaApp({super.key});

  @override
  State<IgiyaApp> createState() => _IgiyaAppState();
}

class _IgiyaAppState extends State<IgiyaApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _guideHider = _GuideHider();

  // Chosen once at start; later screens are opened with the Navigator.
  // A student saved by an older app version has no login token yet, so they
  // see the login page once, with their name already typed in.
  // A teacher who opened the Admin Dashboard (teacher name + secret key) goes straight back to it.
  late final Widget _home = Services.session.admin != null
      ? const AdminDashboardScreen()
      : Services.session.isLoggedIn
          ? const HomeScreen()
          : LoginScreen(initialName: Services.session.student?.name);

  // Learners first see Giya drive the e-jeep in while the words load; teachers go straight to the dashboard.
  late final Widget _start = Services.session.admin != null ? _home : SplashScreen(next: _home);

  /// The look (light / dark) the pages were last built with.
  bool _builtDark = AppColors.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Services.settings.deviceDark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    Services.settings.appearance.addListener(_lookChanged);
    Services.session.signedOut.addListener(_backToLogin);
    QuestCelebrations.start(_messenger); // "You finished all of today's quests!"
    Services.game.streakGrew.addListener(_streakGrew); // "🔥 5-day streak!" on the first answer of the day
    OwlGuide.attach(_navigator); // Giya can appear on any screen and cheer every answer
  }

  /// "Device setting": follows the phone's or tablet's own light / dark setting.
  @override
  void didChangePlatformBrightness() {
    Services.settings.deviceDark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
  }

  /// Light ↔ dark: every page already open (Home under Settings, Giya, dialogs) is built again with the new
  /// colors, keeping where the learner is.
  void _lookChanged() {
    if (_builtDark == AppColors.dark) return;
    _builtDark = AppColors.dark;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      if (mounted) (context as Element).visitChildren(rebuild);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Services.settings.appearance.removeListener(_lookChanged);
    Services.session.signedOut.removeListener(_backToLogin);
    Services.game.streakGrew.removeListener(_streakGrew);
    super.dispose();
  }

  void _streakGrew() {
    final overlay = _navigator.currentState?.overlay;
    final days = Services.game.streakGrew.value;
    if (overlay != null && days > 0) StreakToast.show(overlay, days);
  }

  /// The teacher unlinked this tablet: go back to the login page.
  void _backToLogin() {
    Services.heartbeat.stop();
    _navigator.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(
          notice: 'Your teacher unlinked this tablet. Pick a nickname to start again. Your teacher still has your stars.',
        ),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when Settings change the text size or animations.
    return ValueListenableBuilder<int>(
      valueListenable: Services.settings.appearance,
      builder: (context, _, __) => MaterialApp(
        title: 'iGiya',
        navigatorKey: _navigator,
        navigatorObservers: [_guideHider],
        scaffoldMessengerKey: _messenger,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(animations: Services.settings.animations),
        // Keep the real viewport so phone layouts can scroll and receive taps.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(Services.settings.textSize.scale)),
          // Giya the owl stays above every screen (hidden on the Welcome page and the Teacher Dashboard).
          child: ClickSounds(child: Stack(children: [child ?? const SizedBox.shrink(), OwlGuide.layer()])),
        ),
        home: _start,
      ),
    );
  }
}

/// Tells Giya when the screen changes (she goes back to her corner) and when a dialog opens (she waits behind it).
class _GuideHider extends NavigatorObserver {
  void _changed(Route<dynamic> route, int popup) {
    if (route is PopupRoute) {
      OwlGuide.routeChanged(popupDelta: popup);
    } else if (route is PageRoute) {
      OwlGuide.routeChanged();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route, 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route, -1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route, -1);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute) OwlGuide.routeChanged();
  }
}
