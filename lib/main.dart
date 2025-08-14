import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'MainNavScreen.dart';
import 'auth_screen.dart'; // [جديد] استيراد شاشة المصادقة
import 'splash_screen.dart'; 

// نقطة الدخول الرئيسية للتطبيق
Future<void> main() async {
  // التأكد من تهيئة الارتباطات قبل استدعاء أي كود أصلي
  WidgetsFlutterBinding.ensureInitialized();

  // تحميل متغيرات البيئة من ملف .env
  await dotenv.load(fileName: ".env");

  // تهيئة Firebase مرة واحدة فقط عند بدء التشغيل
  await Firebase.initializeApp(
    // options: DefaultFirebaseOptions.currentPlatform, // Uncomment if you use FlutterFire CLI
  );

  // تشغيل التطبيق
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return MaterialApp(
      title: 'بعنصتك',
      debugShowCheckedModeBanner: false,

      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ar', ''), // Arabic, no country code
      ],
      locale: const Locale('ar', ''),

      theme: ThemeData(
        fontFamily: GoogleFonts.cairo().fontFamily,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7B1FA2),
          brightness: Brightness.dark,
          primary: const Color(0xFF9C27B0),
          secondary: const Color(0xFFFFA000),
          background: const Color(0xFF121212),
          surface: const Color(0xFF1E1E1E),
          onPrimary: Colors.white,
          onSecondary: Colors.black,
          onError: Colors.white,
          onBackground: Colors.white,
          onSurface: Colors.white,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF121212),
        appBarTheme: AppBarTheme(
          backgroundColor: const Color(0xFF1F1F1F),
          elevation: 0,
          centerTitle: true,
          titleTextStyle: GoogleFonts.cairo(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF2C2C2C),
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: const Color(0xFFFFA000), width: 2),
          ),
          labelStyle: GoogleFonts.cairo(color: Colors.white70),
          hintStyle: GoogleFonts.cairo(color: Colors.white54),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFFA000),
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
            textStyle: GoogleFonts.cairo(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF1E1E1E),
          elevation: 4,
          shadowColor: Colors.black.withOpacity(0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15.0),
            side: BorderSide(color: Colors.grey.withOpacity(0.2), width: 1),
          ),
        ),
        textTheme: GoogleFonts.cairoTextTheme(textTheme).apply(
          bodyColor: Colors.white.withOpacity(0.9),
          displayColor: Colors.white,
        ),
        iconTheme: IconThemeData(
          color: Colors.grey[400]
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
           backgroundColor: const Color(0xFF1F1F1F),
           selectedItemColor: const Color(0xFFFFA000),
           unselectedItemColor: Colors.grey[500],
           type: BottomNavigationBarType.fixed,
           selectedLabelStyle: GoogleFonts.cairo(fontWeight: FontWeight.bold),
           unselectedLabelStyle: GoogleFonts.cairo(),
        )
      ),
      home: const SplashScreen(),
    );
  }
}

// --- [تعديل جذري] هذا الـ Widget يعالج تدفق المصادقة ---
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    // StreamBuilder يعيد بناء الواجهة كلما تغيرت حالة المصادقة
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // أثناء انتظار البيانات، أظهر مؤشر تحميل
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator())
          );
        }

        // إذا كان هناك مستخدم مسجل دخوله، انتقل للشاشة الرئيسية
        if (snapshot.hasData) {
          return const MainNavScreen();
        }

        // إذا لم يكن هناك مستخدم، انتقل لشاشة تسجيل الدخول
        return const AuthScreen();
      },
    );
  }
}
