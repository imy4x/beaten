import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  var _isLogin = true;
  var _isLoading = false;
  // [جديد] متغير حالة للتحكم في رؤية كلمة المرور
  var _isPasswordVisible = false;

  // Controllers for input fields
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  // [جديد] دالة لعرض نافذة منبثقة بالرسائل
  void _showErrorDialog(String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حدث خطأ'),
        content: Text(message),
        actions: [
          TextButton(
            child: const Text('حسنًا'),
            onPressed: () {
              Navigator.of(ctx).pop();
            },
          )
        ],
      ),
    );
  }

  String _generateRandomId(int length) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(Iterable.generate(
        length, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
  }

  void _trySubmit() async {
    final isValid = _formKey.currentState?.validate() ?? false;
    FocusScope.of(context).unfocus();

    if (!isValid) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();
    final auth = FirebaseAuth.instance;
    final firestore = FirebaseFirestore.instance;

    try {
      if (_isLogin) {
        final userQuery = await firestore
            .collection('users')
            .where('username', isEqualTo: username)
            .limit(1)
            .get();

        if (userQuery.docs.isEmpty) {
          // [تعديل] استخدام رسالة خطأ واضحة
          throw FirebaseAuthException(code: 'user-not-found');
        }

        final userDoc = userQuery.docs.first.data();
        final email = userDoc['email'] as String?;

        if (email == null) {
          throw Exception('خطأ في بيانات المستخدم، الرجاء التواصل مع الدعم.');
        }

        await auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        final usernameQuery = await firestore
            .collection('users')
            .where('username', isEqualTo: username)
            .limit(1)
            .get();

        if (usernameQuery.docs.isNotEmpty) {
          throw Exception('اسم المستخدم هذا مستخدم بالفعل، اختر اسمًا آخر');
        }

        final email = '$username@balot.app';

        final userCredential = await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );

        final user = userCredential.user;
        if (user == null) {
          throw Exception("فشل إنشاء المستخدم، الرجاء المحاولة مرة أخرى.");
        }

        String customId;
        bool idExists;
        do {
          customId = _generateRandomId(6);
          final idQuery = await firestore.collection('users').where('user_id', isEqualTo: customId).limit(1).get();
          idExists = idQuery.docs.isNotEmpty;
        } while (idExists);

        await firestore.collection('users').doc(user.uid).set({
          'username': username,
          'displayName': _displayNameController.text.trim(),
          'email': email,
          'user_id': customId,
          'friends': [],
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseAuthException catch (e) {
      var message = 'حدث خطأ ما.';
      // [تعديل] رسالة خطأ مخصصة وواضحة
      if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
        message = 'اسم المستخدم أو كلمة المرور غير صحيحة.';
      } else {
        message = 'فشل المصادقة. الرجاء المحاولة مرة أخرى.';
      }
      // [تعديل] استبدال SnackBar بـ Dialog
      _showErrorDialog(message);
    } catch (e) {
      // [تعديل] استبدال SnackBar بـ Dialog
      _showErrorDialog(e.toString().replaceAll("Exception: ", ""));
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.sports_esports_rounded,
                size: 80,
                color: Theme.of(context).colorScheme.secondary,
              ),
              const SizedBox(height: 24),
              Text(
                _isLogin ? 'تسجيل الدخول' : 'إنشاء حساب جديد',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 32),
              Card(
                elevation: 8,
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_isLogin)
                          TextFormField(
                            key: const ValueKey('displayName'),
                            controller: _displayNameController,
                            decoration: const InputDecoration(labelText: 'الاسم (مثال: محمد)'),
                            validator: (value) {
                              if (value == null || value.trim().length < 2) {
                                return 'الاسم يجب أن يكون حرفين على الأقل.';
                              }
                              return null;
                            },
                          ),
                        if (!_isLogin) const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('username'),
                          controller: _usernameController,
                          decoration: const InputDecoration(labelText: 'اسم المستخدم (انجليزي)', hintText: 'example_user'),
                          validator: (value) {
                            if (value == null || !RegExp(r'^[a-zA-Z0-9_]{3,15}$').hasMatch(value.trim())) {
                              return 'يجب أن يكون من 3-15 حرف إنجليزي أو رقم أو "_".';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('password'),
                          controller: _passwordController,
                          // [تعديل] إضافة أيقونة لإظهار/إخفاء كلمة المرور
                          decoration: InputDecoration(
                            labelText: 'كلمة المرور',
                            suffixIcon: IconButton(
                              icon: Icon(
                                _isPasswordVisible ? Icons.visibility_off : Icons.visibility,
                              ),
                              onPressed: () {
                                setState(() {
                                  _isPasswordVisible = !_isPasswordVisible;
                                });
                              },
                            ),
                          ),
                          // [تعديل] التحكم في إخفاء النص
                          obscureText: !_isPasswordVisible,
                          validator: (value) {
                            if (value == null || value.length < 6) {
                              return 'كلمة المرور يجب أن تكون 6 أحرف على الأقل.';
                            }
                            return null;
                          },
                        ),
                        if (!_isLogin) const SizedBox(height: 12),
                        if (!_isLogin)
                          TextFormField(
                            key: const ValueKey('confirmPassword'),
                            controller: _confirmPasswordController,
                            decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور'),
                            obscureText: !_isPasswordVisible,
                            validator: (value) {
                              if (value != _passwordController.text) {
                                return 'كلمتا المرور غير متطابقتين.';
                              }
                              return null;
                            },
                          ),
                        const SizedBox(height: 24),
                        if (_isLoading)
                          const CircularProgressIndicator(),
                        if (!_isLoading)
                          ElevatedButton(
                            onPressed: _trySubmit,
                            style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
                            child: Text(_isLogin ? 'تسجيل الدخول' : 'إنشاء حساب'),
                          ),
                        if (!_isLoading)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _isLogin = !_isLogin;
                                _formKey.currentState?.reset();
                              });
                            },
                            child: Text(_isLogin ? 'ليس لديك حساب؟ سجل الآن' : 'لدي حساب بالفعل'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
