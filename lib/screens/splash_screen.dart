import 'dart:async';

import 'package:flutter/material.dart';

import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/owl_guide.dart';
import '../widgets/owl_loader.dart';

/// The opening: Giya drives the iGiya e-jeep in while the words load (at least 2 seconds, at most 6),
/// then the Welcome page or Home opens.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});

  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    OwlGuide.away(true); // Giya is busy driving the e-jeep here
    _go();
  }

  Future<void> _go() async {
    final words = Services.words.load().timeout(const Duration(seconds: 6)).catchError((Object _) {});
    await Future.wait([words, Future<void>.delayed(Duration(milliseconds: AppLook.animations ? 2400 : 600))]);
    if (!mounted) return;
    OwlGuide.away(false);
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: AppLook.duration(450),
      pageBuilder: (_, __, ___) => widget.next,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const FittedBox(fit: BoxFit.scaleDown, child: IgiyaLogo()),
                const SizedBox(height: 24),
                OwlLoader(ride: true, size: (w * 0.8).clamp(240.0, 520.0), message: 'Giya is driving the e-jeep…'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
