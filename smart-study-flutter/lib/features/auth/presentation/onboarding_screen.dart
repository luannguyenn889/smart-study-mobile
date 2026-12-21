import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/storage_providers.dart';

/// Immutable slide data for the Onboarding carousel.
@immutable
class OnboardingSlide {
  const OnboardingSlide({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

const List<OnboardingSlide> _defaultSlides = <OnboardingSlide>[
  OnboardingSlide(
    icon: Icons.menu_book_rounded,
    title: 'Học thông minh hơn mỗi ngày',
    description:
        'Tổ chức môn học và giáo trình PDF gọn gàng trong một thư viện duy nhất.',
  ),
  OnboardingSlide(
    icon: Icons.auto_awesome_rounded,
    title: 'Hỏi đáp AI có trích dẫn trang gốc',
    description:
        'Đặt câu hỏi trực tiếp từ tài liệu đã tải lên và kiểm chứng nhanh trên đúng trang PDF.',
  ),
  OnboardingSlide(
    icon: Icons.quiz_rounded,
    title: 'Luyện tập Quiz & Flashcards thông minh',
    description:
        'Tự kiểm tra bằng trắc nghiệm 4 đáp án, ôn lại chủ đề yếu và thẻ ghi nhớ đúng hạn.',
  ),
];

/// Connected Onboarding screen that persists completion before navigating.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({
    required this.onGetStarted,
    required this.onLogin,
    super.key,
  });

  final VoidCallback onGetStarted;
  final VoidCallback onLogin;

  Future<void> _markSeenAndRun(WidgetRef ref, VoidCallback action) async {
    await ref.read(preferencesStorageProvider).setHasSeenOnboarding(true);
    action();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OnboardingView(
      slides: _defaultSlides,
      onSkip: () => _markSeenAndRun(ref, onLogin),
      onGetStarted: () => _markSeenAndRun(ref, onGetStarted),
      onLogin: () => _markSeenAndRun(ref, onLogin),
    );
  }
}

/// Stateless presentation widget for Onboarding (testable without providers).
class OnboardingView extends StatefulWidget {
  const OnboardingView({
    required this.slides,
    required this.onSkip,
    required this.onGetStarted,
    required this.onLogin,
    super.key,
  });

  final List<OnboardingSlide> slides;
  final VoidCallback onSkip;
  final VoidCallback onGetStarted;
  final VoidCallback onLogin;

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  bool get _isLastPage => _currentIndex >= widget.slides.length - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handlePrimaryPressed() {
    if (_isLastPage) {
      widget.onGetStarted();
      return;
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final nextPage = _currentIndex + 1;
    if (reduceMotion) {
      _pageController.jumpToPage(nextPage);
    } else {
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 280),
        curve: Curves.fastOutSlowIn,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            children: <Widget>[
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: widget.onSkip,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('Bỏ qua'),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: widget.slides.length,
                  onPageChanged: (index) {
                    setState(() => _currentIndex = index);
                  },
                  itemBuilder: (context, index) {
                    final slide = widget.slides[index];
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 16,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const SizedBox(height: 16),
                          Container(
                            width: 112,
                            height: 112,
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Icon(
                              slide.icon,
                              size: 56,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            slide.title,
                            textAlign: TextAlign.center,
                            style: textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            slide.description,
                            textAlign: TextAlign.center,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(widget.slides.length, (index) {
                  final active = index == _currentIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active
                          ? colorScheme.primary
                          : colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _handlePrimaryPressed,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(_isLastPage ? 'Bắt đầu học' : 'Tiếp tục'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: widget.onLogin,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Đăng nhập'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
