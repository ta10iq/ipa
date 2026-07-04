import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class WelcomeSplashScreen extends StatefulWidget {
  final Widget nextScreen;
  const WelcomeSplashScreen({super.key, required this.nextScreen});

  @override
  State<WelcomeSplashScreen> createState() => _WelcomeSplashScreenState();
}

class _WelcomeSplashScreenState extends State<WelcomeSplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late AnimationController _scaleController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  final List<String> _techWords = ['Python', 'Flutter', 'HTML', 'CSS', 'AI'];
  int _currentWordIndex = -1;
  double _progress = 0;
  Timer? _wordTimer;
  Timer? _progressTimer;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );

    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _scaleController,
      curve: Curves.elasticOut,
    );

    _fadeController.forward();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _scaleController.forward();
    });

    _wordTimer = Timer.periodic(const Duration(milliseconds: 600), (timer) {
      if (!mounted) return;
      if (_currentWordIndex < _techWords.length - 1) {
        setState(() => _currentWordIndex++);
      } else {
        timer.cancel();
      }
    });

    _progressTimer = Timer.periodic(const Duration(milliseconds: 40), (timer) {
      if (!mounted) return;
      if (_progress < 1.0) {
        setState(() => _progress += 0.01);
      } else {
        timer.cancel();
      }
    });

    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) =>
                widget.nextScreen,
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  return FadeTransition(opacity: animation, child: child);
                },
            transitionDuration: const Duration(milliseconds: 500),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _scaleController.dispose();
    _wordTimer?.cancel();
    _progressTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFE3F2FD), Colors.white, Color(0xFFE8F5E9)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 40),
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/logo.jpg',
                          width: 80,
                          height: 80,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.school,
                                size: 60,
                                color: Color(0xFF1B5E20),
                              ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'منصة المنافس التعليمية',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: SizedBox(
                    width: 280,
                    height: 280,
                    child: Lottie.network(
                      'https://assets2.lottiefiles.com/packages/lf20_fcfjwiyb.json',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) =>
                          Lottie.asset(
                            'assets/animations/coding.json',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.code,
                                  size: 120,
                                  color: Color(0xFF1565C0),
                                ),
                          ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: const Text(
                    'تعلّم البرمجة... اصنع مستقبلك',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF37474F),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 40,
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    children: List.generate(_techWords.length, (index) {
                      final visible = index <= _currentWordIndex;
                      return AnimatedOpacity(
                        duration: const Duration(milliseconds: 400),
                        opacity: visible ? 1.0 : 0.0,
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 400),
                          scale: visible ? 1.0 : 0.5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: [
                                const Color(0xFF1565C0),
                                const Color(0xFF00897B),
                                const Color(0xFFE65100),
                                const Color(0xFF6A1B9A),
                                const Color(0xFFC62828),
                              ][index],
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _techWords[index],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 60),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: _progress,
                          minHeight: 6,
                          backgroundColor: Colors.grey.shade200,
                          valueColor: const AlwaysStoppedAnimation(
                            Color(0xFF1B5E20),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'جارٍ تجهيز رحلتك التعليمية...',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
