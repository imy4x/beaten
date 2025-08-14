import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'main.dart'; // To navigate to AuthWrapper

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _iconController;
  late Animation<double> _iconAnimation;
  final List<AnimationController> _starControllers = [];
  final List<Animation<double>> _starAnimations = [];
  final int _starCount = 25;
  final Random _random = Random();

  @override
  void initState() {
    super.initState();

    // --- [تعديل] تحكم في حركة النبض للأيقونة الرئيسية ---
    _iconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true); // .repeat تجعل الحركة تتكرر بشكل لا نهائي

    _iconAnimation = CurvedAnimation(
      parent: _iconController,
      curve: Curves.easeInOut,
    );

    // --- [جديد] إنشاء خلفية متحركة من النجوم ---
    for (int i = 0; i < _starCount; i++) {
      final controller = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: _random.nextInt(2500) + 1500),
      );
      final animation = CurvedAnimation(parent: controller, curve: Curves.easeInOut);
      _starControllers.add(controller);
      _starAnimations.add(animation);

      // بدء حركة كل نجمة بتأخير عشوائي لجعلها تبدو طبيعية
      Future.delayed(Duration(milliseconds: _random.nextInt(1500)), () {
        if (mounted) {
          controller.repeat(reverse: true);
        }
      });
    }

    // الانتقال للشاشة التالية بعد انتهاء المؤقت
    Timer(const Duration(seconds: 4), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) => const AuthWrapper(),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(
                opacity: animation,
                child: child,
              );
            },
            transitionDuration: const Duration(milliseconds: 1000),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _iconController.dispose();
    for (final controller in _starControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212), // خلفية داكنة
      body: Stack(
        children: [
          // --- عرض النجوم المتحركة في الخلفية ---
          ...List.generate(_starCount, (index) {
            final size = _random.nextDouble() * 2.5 + 1; // حجم عشوائي
            final top = _random.nextDouble() * MediaQuery.of(context).size.height;
            final left = _random.nextDouble() * MediaQuery.of(context).size.width;

            return Positioned(
              top: top,
              left: left,
              child: FadeTransition(
                opacity: _starAnimations[index],
                child: Container(
                  width: size,
                  height: size,
                  decoration: const BoxDecoration(
                    color: Colors.white24,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
          // --- [تعديل] الأيقونة الرئيسية والاسم مع حركة نبض وظل متوهج ---
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: 0.95, end: 1.05).animate(_iconAnimation),
                  child: Icon(
                    Icons.sports_esports_rounded,
                    size: 130,
                    color: Theme.of(context).colorScheme.secondary,
                    shadows: [
                      Shadow(
                        color: Theme.of(context).colorScheme.secondary.withOpacity(0.6),
                        blurRadius: 30.0,
                      ),
                       Shadow(
                        color: Colors.black.withOpacity(0.5),
                        blurRadius: 20.0,
                        offset: const Offset(0, 5.0),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FadeTransition(
                  opacity: _iconAnimation,
                  child: Text(
                    'Beaten',
                    style: GoogleFonts.cairo(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: Colors.white.withOpacity(0.9),
                      shadows: [
                        Shadow(
                          color: Theme.of(context).colorScheme.secondary.withOpacity(0.5),
                          blurRadius: 15.0,
                        ),
                      ]
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}