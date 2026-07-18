import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../training/driver_training_content.dart';

/// Formation chauffeur — hub style Uber + leçons courtes.
class DriverTrainingPage extends StatefulWidget {
  const DriverTrainingPage({super.key});

  @override
  State<DriverTrainingPage> createState() => _DriverTrainingPageState();
}

class _DriverTrainingPageState extends State<DriverTrainingPage> {
  String? _driverId;
  final Set<String> _completedIds = <String>{};
  DriverTrainingModule? _activeModule;
  int _slideIndex = 0;
  bool _loading = true;
  bool _saving = false;
  late final PageController _slideController;

  @override
  void initState() {
    super.initState();
    _slideController = PageController();
    _bootstrap();
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final id = await SessionService.getDriverId();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_progressKey(id)) ?? const <String>[];
    if (!mounted) return;
    setState(() {
      _driverId = id;
      _completedIds
        ..clear()
        ..addAll(saved);
      _loading = false;
    });
  }

  String _progressKey(String? driverId) =>
      'driver_training_v${kDriverTrainingVersion}_${driverId ?? 'anon'}';

  Future<void> _persistProgress() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _progressKey(_driverId),
      _completedIds.toList(growable: false),
    );
  }

  int get _doneCount => DriverTrainingContent.modules
      .where((m) => _completedIds.contains(m.id))
      .length;

  bool get _allDone => _doneCount >= DriverTrainingContent.modules.length;

  void _openModule(DriverTrainingModule module) {
    HapticFeedbackHelper.selection();
    setState(() {
      _activeModule = module;
      _slideIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_slideController.hasClients) {
        _slideController.jumpToPage(0);
      }
    });
  }

  void _closeModule() {
    setState(() {
      _activeModule = null;
      _slideIndex = 0;
    });
  }

  Future<void> _completeCurrentModule() async {
    final module = _activeModule;
    if (module == null) return;
    HapticFeedbackHelper.light();
    setState(() => _completedIds.add(module.id));
    await _persistProgress();
    if (!mounted) return;
    setState(() {
      _activeModule = null;
      _slideIndex = 0;
    });
  }

  Future<void> _finishTraining() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final driverId = _driverId ?? await SessionService.getDriverId();
      if (driverId != null) {
        await FirestoreService().updateDriver(driverId, {
          'trainingCompletedAt': DateTime.now().toIso8601String(),
          'trainingVersion': kDriverTrainingVersion,
        });
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('training_banner_dismissed_$driverId', true);
      }
      if (!mounted) return;
      context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkScaffold : const Color(0xFFF7F7F7),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _activeModule == null
                    ? _HubView(
                        key: const ValueKey('training-hub'),
                        doneCount: _doneCount,
                        total: DriverTrainingContent.modules.length,
                        completedIds: _completedIds,
                        allDone: _allDone,
                        saving: _saving,
                        onClose: () => context.pop(),
                        onOpenModule: _openModule,
                        onFinish: _allDone ? _finishTraining : null,
                      )
                    : _LessonView(
                        key: ValueKey('lesson-${_activeModule!.id}'),
                        module: _activeModule!,
                        controller: _slideController,
                        slideIndex: _slideIndex,
                        onSlideChanged: (i) => setState(() => _slideIndex = i),
                        onBack: _closeModule,
                        onNext: () {
                          final last = _activeModule!.slides.length - 1;
                          if (_slideIndex < last) {
                            _slideController.nextPage(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                            );
                          } else {
                            _completeCurrentModule();
                          }
                        },
                      ),
              ),
      ),
    );
  }
}

class _HubView extends StatelessWidget {
  const _HubView({
    super.key,
    required this.doneCount,
    required this.total,
    required this.completedIds,
    required this.allDone,
    required this.saving,
    required this.onClose,
    required this.onOpenModule,
    required this.onFinish,
  });

  final int doneCount;
  final int total;
  final Set<String> completedIds;
  final bool allDone;
  final bool saving;
  final VoidCallback onClose;
  final ValueChanged<DriverTrainingModule> onOpenModule;
  final VoidCallback? onFinish;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final progress = total == 0 ? 0.0 : doneCount / total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Fermer',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
              Expanded(
                child: Text(
                  'Formation',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Apprends à conduire avec Dréba',
                style: GoogleFonts.poppins(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  letterSpacing: -0.4,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Modules courts. Une idée par écran. Comme un vrai parcours pro.',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  height: 1.4,
                  color: isDark
                      ? AppTheme.darkTextSecondary
                      : AppTheme.grey600,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    '$doneCount / $total modules',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accentGold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    allDone ? 'Prêt' : 'En cours',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppTheme.darkTextTertiary
                          : AppTheme.grey500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: isDark
                      ? AppTheme.darkBorder
                      : AppTheme.grey200,
                  color: AppTheme.accentGold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: DriverTrainingContent.modules.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final module = DriverTrainingContent.modules[index];
              final done = completedIds.contains(module.id);
              return _ModuleTile(
                index: index + 1,
                module: module,
                done: done,
                onTap: () => onOpenModule(module),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: (allDone && !saving) ? onFinish : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryBlack,
                disabledBackgroundColor: isDark
                    ? AppTheme.darkBorder
                    : AppTheme.grey300,
                foregroundColor: Colors.white,
                disabledForegroundColor: isDark
                    ? AppTheme.darkTextTertiary
                    : AppTheme.grey500,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      allDone
                          ? 'Terminer la formation'
                          : 'Termine les modules pour valider',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.index,
    required this.module,
    required this.done,
    required this.onTap,
  });

  final int index;
  final DriverTrainingModule module;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: isDark ? AppTheme.darkCard : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: done
                  ? AppTheme.accentGold.withValues(alpha: 0.45)
                  : (isDark ? AppTheme.darkBorder : AppTheme.grey200),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: module.accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(module.icon, color: module.accent, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$index. ${module.title}',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      module.subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        height: 1.3,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.grey600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                done
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                color: done
                    ? AppTheme.accentGold
                    : (isDark ? AppTheme.darkTextTertiary : AppTheme.grey400),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LessonView extends StatelessWidget {
  const _LessonView({
    super.key,
    required this.module,
    required this.controller,
    required this.slideIndex,
    required this.onSlideChanged,
    required this.onBack,
    required this.onNext,
  });

  final DriverTrainingModule module;
  final PageController controller;
  final int slideIndex;
  final ValueChanged<int> onSlideChanged;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final total = module.slides.length;
    final isLast = slideIndex >= total - 1;
    final progress = total == 0 ? 0.0 : (slideIndex + 1) / total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Retour',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(
                  module.title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  '${slideIndex + 1}/$total',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accentGold,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: isDark ? AppTheme.darkBorder : AppTheme.grey200,
              color: module.accent,
            ),
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: controller,
            itemCount: total,
            onPageChanged: onSlideChanged,
            itemBuilder: (context, index) {
              final slide = module.slides[index];
              return _SlideBody(module: module, slide: slide);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: onNext,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryBlack,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                isLast ? 'Module terminé' : 'Continuer',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SlideBody extends StatelessWidget {
  const _SlideBody({required this.module, required this.slide});

  final DriverTrainingModule module;
  final DriverTrainingSlide slide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: module.accent.withValues(alpha: isDark ? 0.22 : 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(module.icon, size: 32, color: module.accent),
          ),
          const SizedBox(height: 22),
          Text(
            slide.title,
            style: GoogleFonts.poppins(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              height: 1.15,
              letterSpacing: -0.5,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            slide.body,
            style: GoogleFonts.poppins(
              fontSize: 16,
              height: 1.5,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.grey700,
            ),
          ),
          if (slide.bullets.isNotEmpty) ...[
            const SizedBox(height: 22),
            ...slide.bullets.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 3),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: AppTheme.accentGold,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        b,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (slide.tip != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? AppTheme.darkSurfaceContainer
                    : const Color(0xFFFFF8E7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.accentGold.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: AppTheme.accentGold,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      slide.tip!,
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        height: 1.4,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
