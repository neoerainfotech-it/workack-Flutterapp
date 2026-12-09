import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';
import 'login_screen.dart';

class OnboardingContent {
  final String title;
  final String description;

  const OnboardingContent({
    required this.title,
    required this.description,
  });
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  late final PageController _controller;
  late final AnimationController _floatController;
  double _currentPage = 0;

  static const List<OnboardingContent> _contents = [
    OnboardingContent(
      title: 'Effortless Workforce\nManagement',
      description:
          'Automate daily check-ins, breaks, and team coordination in real time.',
    ),
    OnboardingContent(
      title: 'Precision in Every\nData Point',
      description:
          'Monitor live attendance, leave balances, and work patterns effortlessly.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    _controller.addListener(() {
      if (!mounted) return;
      setState(() {
        _currentPage = _controller.page ?? 0;
      });
    });

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    _floatController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboardingCompleted', true);
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const LoginScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final activeIndex = _currentPage.round().clamp(0, _contents.length - 1);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      body: Stack(
        children: [
          // Soft ambient gradient backdrop
          Container(
            height: size.height * 0.65,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFECFDF5),
                  Color(0xFFF0FDFA),
                  Color(0xFFF8FAFC),
                ],
              ),
            ),
          ),

          // LAYER 1: Animated Live Showcase (Replaces static mockup PNGs)
          Positioned(
            top: MediaQuery.of(context).padding.top + 48,
            left: 0,
            right: 0,
            height: size.height * 0.50,
            child: PageView.builder(
              controller: _controller,
              itemCount: _contents.length,
              itemBuilder: (_, i) {
                final dist = (_currentPage - i).abs();
                final scale = (1 - dist * 0.12).clamp(0.88, 1.0);
                final opacity = (1 - dist * 0.5).clamp(0.4, 1.0);

                return Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: AnimatedBuilder(
                      animation: _floatController,
                      builder: (context, child) {
                        final dy = math.sin(_floatController.value * math.pi) * 8;
                        return Transform.translate(
                          offset: Offset(0, -dy),
                          child: child,
                        );
                      },
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: i == 0
                                ? _WorkforceIllustration(
                                    pulse: _floatController,
                                  )
                                : _AnalyticsIllustration(
                                    pulse: _floatController,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // LAYER 2: Skip Button
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            right: 18,
            child: TextButton(
              onPressed: _completeOnboarding,
              child: Text(
                'Skip',
                style: GoogleFonts.inter(
                  color: const Color(0xFF135D58),
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
          ),

          // LAYER 3: Bottom Content Sheet
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                24,
                28,
                24,
                MediaQuery.of(context).padding.bottom + 24,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(36),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 28,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _contents.length,
                        (index) => _buildDot(index, activeIndex),
                      ),
                    ),
                    const SizedBox(height: 24),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      child: Column(
                        key: ValueKey(activeIndex),
                        children: [
                          Text(
                            _contents[activeIndex].title,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                              color: kTextDark,
                              height: 1.2,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _contents[activeIndex].description,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              color: const Color(0xFF64748B),
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: () {
                          if (activeIndex == _contents.length - 1) {
                            _completeOnboarding();
                          } else {
                            _controller.nextPage(
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeInOutCubic,
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kPrimaryGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          activeIndex == _contents.length - 1
                              ? 'Get Started'
                              : 'Next',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDot(int index, int activeIndex) {
    final isSelected = activeIndex == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      height: 8,
      width: isSelected ? 24 : 8,
      decoration: BoxDecoration(
        color: isSelected ? kPrimaryGreen : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

// =============================================================================
// ANIMATED VECTOR SHOWCASE WIDGETS (NO STATIC SCREENSHOT IMAGES)
// =============================================================================

class _WorkforceIllustration extends StatelessWidget {
  final Animation<double> pulse;

  const _WorkforceIllustration({required this.pulse});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF135D58).withValues(alpha: 0.10),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  color: kPrimaryGreen,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Smart Attendance',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                      ),
                    ),
                    Text(
                      'Live check-in & geofence ready',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              FadeTransition(
                opacity: Tween<double>(begin: 0.5, end: 1.0).animate(pulse),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Text(
                    'LIVE',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF065F46),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _FeatureTile(
            icon: Icons.login_rounded,
            title: 'One-Tap Check In & Out',
            subtitle: 'Verified face & office location',
            accent: kPrimaryGreen,
          ),
          const SizedBox(height: 10),
          _FeatureTile(
            icon: Icons.coffee_rounded,
            title: 'Break & Shift Tracking',
            subtitle: 'Accurate net work hours',
            accent: const Color(0xFFD97706),
          ),
          const SizedBox(height: 10),
          _FeatureTile(
            icon: Icons.chat_bubble_rounded,
            title: 'Instant Team Chat',
            subtitle: 'Direct & group messaging',
            accent: const Color(0xFF135D58),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsIllustration extends StatelessWidget {
  final Animation<double> pulse;

  const _AnalyticsIllustration({required this.pulse});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF135D58).withValues(alpha: 0.10),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDFA),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: Color(0xFF135D58),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Real-Time Insights',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                      ),
                    ),
                    Text(
                      'Attendance, leaves & tasks',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _AnimatedBarRow(label: 'Attendance Consistency', factor: 0.92, pulse: pulse),
          const SizedBox(height: 12),
          _AnimatedBarRow(label: 'Leave & WFH Sync', factor: 0.78, pulse: pulse),
          const SizedBox(height: 12),
          _AnimatedBarRow(label: 'Task Completion', factor: 0.85, pulse: pulse),
        ],
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;

  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: kTextDark,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            size: 16,
            color: Color(0xFF10B981),
          ),
        ],
      ),
    );
  }
}

class _AnimatedBarRow extends StatelessWidget {
  final String label;
  final double factor;
  final Animation<double> pulse;

  const _AnimatedBarRow({
    required this.label,
    required this.factor,
    required this.pulse,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: kTextDark,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: Stack(
            children: [
              Container(height: 8, color: const Color(0xFFF1F5F9)),
              AnimatedBuilder(
                animation: pulse,
                builder: (context, _) {
                  final animated = (factor - 0.06 + (0.06 * pulse.value)).clamp(0.0, 1.0);
                  return FractionallySizedBox(
                    widthFactor: animated,
                    child: Container(
                      height: 8,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF135D58), Color(0xFF10B981)],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
