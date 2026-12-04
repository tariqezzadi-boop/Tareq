import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/audio/native_audio_bridge.dart';
import '../../core/responsive/device_adaptation.dart';
import '../../core/theme/app_theme.dart';
import '../../data/datasources/local_music_datasource.dart';

enum SettingsSubPage {
  main,
  audio,
  storage,
  appearance,
  notifications,
  about,
  privacy,
  terms,
  support,
}

class SettingsScreen extends StatefulWidget {
  final bool isArabic;
  final String themePreference; // 'system' | 'light' | 'dark'
  final String languagePreference; // 'system' | 'ar' | 'en'
  final int localTracksCount;
  final AudioSettingsData audioSettings;
  final ValueChanged<AudioSettingsData> onAudioSettingsChanged;
  final ValueChanged<String> onThemePreferenceChanged;
  final ValueChanged<String> onLanguagePreferenceChanged;
  final ValueChanged<bool>? onSubPageChanged;

  const SettingsScreen({
    super.key,
    required this.isArabic,
    required this.themePreference,
    required this.languagePreference,
    required this.localTracksCount,
    required this.audioSettings,
    required this.onAudioSettingsChanged,
    required this.onThemePreferenceChanged,
    required this.onLanguagePreferenceChanged,
    this.onSubPageChanged,
  });

  @override
  State<SettingsScreen> createState() => SettingsScreenState();
}

class SettingsScreenState extends State<SettingsScreen>
    with AutomaticKeepAliveClientMixin, TickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;

  SettingsSubPage _subPage = SettingsSubPage.main;
  double _subSwipeDx = 0.0;
  double _lastSubSwipeDir = 1.0;
  bool _isSubSwiping = false;
  bool _skipNextSwitchAnim = false;
  late final AnimationController _subSwipeController;
  Animation<double>? _subSwipeAnim;
  SettingsSubPage? _pendingPopTarget;
  late bool _dataSaver;
  late bool _newReleases;
  late bool _privacyActivity;
  late double _speedRate;
  late double _reverbMultiplier;
  late String _equalizer;
  late String _eqProfile;
  int? _activeEqBandIdx;
  late List<double> _customEqBands;
  static const List<String> _eqFreqLabels = [
    '63',
    '125',
    '250',
    '500',
    '1k',
    '2k',
    '4k',
    '8k',
    '16k',
  ];
  static const Map<String, List<double>> _eqProfilePresets = {
    'normal': [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    'pop': [1.5, 3.0, 4.0, 2.0, -1.0, 1.0, 3.5, 4.5, 3.0],
    'classic': [4.0, 3.0, 2.0, 0.0, -1.0, 0.0, 2.5, 3.5, 4.0],
    'jazz': [3.5, 2.0, -1.0, 2.0, 3.5, 2.5, 1.0, 2.5, 3.0],
    'rock': [5.0, 4.0, 2.0, -1.5, -2.0, 1.0, 3.5, 5.0, 5.5],
  };
  late String _audioQuality;
  int? _sleepTimer;
  AudioCacheStats _cacheStats = const AudioCacheStats(cacheBytes: 0, cachedFiles: 0);
  bool _cacheCleared = false;
  bool _supportSent = false;
  Timer? _persistDebounce;
  DateTime _lastLiveAudioAt = DateTime.fromMillisecondsSinceEpoch(0);

  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _subSwipeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 195),
    )..addListener(() {
        if (!mounted || _subSwipeAnim == null) return;
        setState(() {
          _subSwipeDx = _subSwipeAnim!.value;
        });
      });
    _subSwipeController.addStatusListener((status) {
      if (!mounted || status != AnimationStatus.completed) return;
      final popTarget = _pendingPopTarget;
      _pendingPopTarget = null;
      if (popTarget != null) {
        _setSubPage(popTarget, instant: true);
      } else {
        setState(() {
          _isSubSwiping = false;
          _subSwipeDx = 0.0;
        });
      }
    });
    _syncFromWidgetSettings(widget.audioSettings);
    _refreshCacheStats();
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audioSettings != widget.audioSettings) {
      _syncFromWidgetSettings(widget.audioSettings);
    }
  }

  void _syncFromWidgetSettings(AudioSettingsData s) {
    _speedRate = s.speedRate;
    _reverbMultiplier = s.reverbMultiplier;
    _equalizer = s.equalizer;
    _eqProfile = s.eqProfile;
    _customEqBands = List<double>.from(s.customEqBands);
    _audioQuality = s.audioQuality;
    _dataSaver = s.dataSaver;
    _newReleases = s.newReleases;
    _privacyActivity = s.privacyActivity;
  }

  void _persistAudioSettings({bool immediate = true}) {
    void commit() {
      widget.onAudioSettingsChanged(
        AudioSettingsData(
          speedRate: _speedRate,
          reverbMultiplier: _reverbMultiplier,
          equalizer: _equalizer,
          eqProfile: _eqProfile,
          customEqBands: List<double>.from(_customEqBands),
          audioQuality: _audioQuality,
          dataSaver: _dataSaver,
          newReleases: _newReleases,
          privacyActivity: _privacyActivity,
        ),
      );
    }

    _persistDebounce?.cancel();
    if (immediate) {
      commit();
    } else {
      _persistDebounce = Timer(const Duration(milliseconds: 280), commit);
    }
  }

  bool _canDispatchLiveAudio({bool force = false}) {
    if (force) return true;
    final now = DateTime.now();
    if (now.difference(_lastLiveAudioAt).inMilliseconds < 40) {
      return false;
    }
    _lastLiveAudioAt = now;
    return true;
  }

  Future<void> _refreshCacheStats() async {
    final stats = await NativeAudioBridge.instance.getAudioCacheStats();
    if (!mounted) return;
    setState(() {
      _cacheStats = stats;
    });
  }

  List<double> get _activeEqBands =>
      _eqProfile == 'custom'
          ? _customEqBands
          : (_eqProfilePresets[_eqProfile] ?? List<double>.filled(9, 0.0));

  @override
  void dispose() {
    _subSwipeController.dispose();
    _persistDebounce?.cancel();
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  SettingsSubPage _parentOf(SettingsSubPage page) {
    switch (page) {
      case SettingsSubPage.privacy:
      case SettingsSubPage.terms:
      case SettingsSubPage.support:
        return SettingsSubPage.about;
      case SettingsSubPage.audio:
      case SettingsSubPage.storage:
      case SettingsSubPage.appearance:
      case SettingsSubPage.notifications:
      case SettingsSubPage.about:
      case SettingsSubPage.main:
        return SettingsSubPage.main;
    }
  }

  void _animateSubSwipeTo(double targetDx, {SettingsSubPage? popTarget}) {
    _pendingPopTarget = popTarget;
    _subSwipeAnim = Tween<double>(begin: _subSwipeDx, end: targetDx).animate(
      CurvedAnimation(parent: _subSwipeController, curve: Curves.easeOutCubic),
    );
    _subSwipeController.forward(from: 0.0);
  }

  void _setSubPage(SettingsSubPage next, {bool instant = false}) {
    _subSwipeController.stop();
    _pendingPopTarget = null;
    final wasSub = _subPage != SettingsSubPage.main;
    final isSub = next != SettingsSubPage.main;
    setState(() {
      _skipNextSwitchAnim = instant;
      _subPage = next;
      _subSwipeDx = 0.0;
      _isSubSwiping = false;
    });
    if (instant) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _skipNextSwitchAnim) {
          _skipNextSwitchAnim = false;
        }
      });
    }
    if (wasSub != isSub) {
      widget.onSubPageChanged?.call(isSub);
    }
  }

  void _navigateTo(SettingsSubPage page) {
    _setSubPage(page);
    if (page == SettingsSubPage.storage) {
      _refreshCacheStats();
    }
  }

  bool handleSystemBack() {
    if (_subPage == SettingsSubPage.main) {
      return false;
    }
    _setSubPage(_parentOf(_subPage));
    return true;
  }

  void _goBack([SettingsSubPage target = SettingsSubPage.main]) {
    _setSubPage(target);
  }

  String _themeBadge(bool isAr, bool isDark) {
    switch (widget.themePreference) {
      case 'light':
        return isAr ? 'فاتح' : 'Light';
      case 'dark':
        return isAr ? 'داكن' : 'Dark';
      case 'system':
      default:
        return isAr
            ? 'النظام (${isDark ? 'داكن' : 'فاتح'})'
            : 'System (${isDark ? 'Dark' : 'Light'})';
    }
  }

  String _languageBadge(bool isAr) {
    switch (widget.languagePreference) {
      case 'ar':
        return 'العربية';
      case 'en':
        return 'English';
      case 'system':
      default:
        return isAr
            ? 'النظام (${isAr ? 'العربية' : 'EN'})'
            : 'System (${isAr ? 'AR' : 'EN'})';
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isAr = widget.isArabic;
    final colors = AppColors.of(context);
    final adapt = DeviceAdaptation.of(context);
    final inSubPage = _subPage != SettingsSubPage.main;

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth > 0 ? constraints.maxWidth : 360.0;
            final showParentLayer = inSubPage &&
                (_subSwipeDx > 0.0 ||
                    (isAr && _subSwipeDx < 0.0) ||
                    _subSwipeController.isAnimating);
            final isNegativeSwipe =
                _subSwipeDx < 0.0 || (_subSwipeDx == 0.0 && _lastSubSwipeDir < 0.0);
            final parentOffsetDx = isNegativeSwipe
                ? _subSwipeDx + maxWidth
                : _subSwipeDx - maxWidth;

            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: inSubPage
                  ? (_) {
                      _subSwipeController.stop();
                      _pendingPopTarget = null;
                      setState(() => _isSubSwiping = true);
                    }
                  : null,
              onHorizontalDragUpdate: inSubPage
                  ? (details) {
                      final next = _subSwipeDx + details.delta.dx;
                      final clamped = isAr
                          ? next.clamp(-maxWidth, maxWidth)
                          : (next <= 0.0
                              ? (next * 0.22).clamp(-48.0, 0.0)
                              : next.clamp(0.0, maxWidth));
                      if (clamped != 0.0) {
                        _lastSubSwipeDir = clamped < 0.0 ? -1.0 : 1.0;
                      }
                      setState(() {
                        _isSubSwiping = true;
                        _subSwipeDx = clamped;
                      });
                    }
                  : null,
                    onHorizontalDragEnd: inSubPage
                        ? (details) {
                            final vx = details.primaryVelocity ?? 0.0;
                            final popDistance = adapt.subPagePopDistance(maxWidth);
                            final flickDistance = adapt.subPageFlickDistance;
                            final flickVelocity = adapt.subPageFlickVelocity;
                            final shouldPop = isAr
                                ? (_subSwipeDx.abs() >= popDistance ||
                                    (_subSwipeDx.abs() >= flickDistance &&
                                        vx.abs() >= flickVelocity))
                                : (_subSwipeDx >= popDistance ||
                                    (_subSwipeDx >= flickDistance &&
                                        vx >= flickVelocity));
                            setState(() => _isSubSwiping = false);
                      if (shouldPop) {
                        final dir = _subSwipeDx < 0.0 ? -1.0 : 1.0;
                        _animateSubSwipeTo(
                          dir * maxWidth,
                          popTarget: _parentOf(_subPage),
                        );
                      } else if (_subSwipeDx != 0.0) {
                        _animateSubSwipeTo(0.0);
                      }
                    }
                  : null,
              onHorizontalDragCancel: inSubPage
                  ? () {
                      setState(() => _isSubSwiping = false);
                      if (_subSwipeDx != 0.0) {
                        _animateSubSwipeTo(0.0);
                      }
                    }
                  : null,
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (showParentLayer)
                      Transform.translate(
                        offset: Offset(parentOffsetDx, 0),
                        child: IgnorePointer(
                          child: Container(
                            color: colors.background,
                            child: _buildPageFor(_parentOf(_subPage), isAr, colors),
                          ),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(inSubPage ? _subSwipeDx : 0.0, 0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.background,
                          boxShadow: showParentLayer
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.32),
                                    blurRadius: 22,
                                    offset: Offset(_subSwipeDx < 0 ? 6 : -6, 0),
                                  ),
                                ]
                              : null,
                        ),
                        child: AnimatedSwitcher(
                          duration: (_isSubSwiping ||
                                  _subSwipeDx != 0.0 ||
                                  _skipNextSwitchAnim ||
                                  _subSwipeController.isAnimating)
                              ? Duration.zero
                              : const Duration(milliseconds: 190),
                          child: _buildPageFor(_subPage, isAr, colors),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPageFor(SettingsSubPage page, bool isAr, AppColors colors) {
    switch (page) {
      case SettingsSubPage.main:
        return _buildMainMenu(isAr, colors);
      case SettingsSubPage.audio:
        return _buildAudioPage(isAr, colors);
      case SettingsSubPage.storage:
        return _buildStoragePage(isAr, colors);
      case SettingsSubPage.appearance:
        return _buildAppearancePage(isAr, colors);
      case SettingsSubPage.notifications:
        return _buildNotificationsPage(isAr, colors);
      case SettingsSubPage.about:
        return _buildAboutPage(isAr, colors);
      case SettingsSubPage.privacy:
        return _buildPrivacyPolicyPage(isAr, colors);
      case SettingsSubPage.terms:
        return _buildTermsPage(isAr, colors);
      case SettingsSubPage.support:
        return _buildSupportPage(isAr, colors);
    }
  }

  // 1. MAIN MENU
  Widget _buildMainMenu(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('main_menu'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        Text(
          isAr ? 'الإعدادات' : 'Settings',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: colors.textPrimary),
        ),
        const SizedBox(height: 16),

        _buildGroupCard(colors, [
          // 1. Audio
          _buildNavRow(
            colors: colors,
            icon: Icons.volume_up_outlined,
            title: isAr ? 'إعدادات التشغيل والصوت' : 'Playback & Audio',
            badge: _audioQuality == '432Hz' ? '432 Hz' : '440 Hz',
            onTap: () => _navigateTo(SettingsSubPage.audio),
          ),
          // 2. Storage
          _buildNavRow(
            colors: colors,
            icon: Icons.sd_storage_outlined,
            title: isAr ? 'التخزين والبيانات' : 'Storage & Data',
            badge: _cacheStats.formattedSize,
            onTap: () => _navigateTo(SettingsSubPage.storage),
          ),
          // 3. Appearance
          _buildNavRow(
            colors: colors,
            icon: colors.isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            title: isAr ? 'المظهر والعرض' : 'Appearance & Display',
            subtitle: _languageBadge(isAr),
            badge: _themeBadge(isAr, colors.isDark),
            onTap: () => _navigateTo(SettingsSubPage.appearance),
          ),
          // 4. Notifications & Privacy
          _buildNavRow(
            colors: colors,
            icon: Icons.notifications_none,
            title: isAr ? 'الإشعارات والخصوصية' : 'Notifications & Privacy',
            onTap: () => _navigateTo(SettingsSubPage.notifications),
          ),
          // 5. About & Support
          _buildNavRow(
            colors: colors,
            icon: Icons.info_outline,
            title: isAr ? 'الدعم وحول التطبيق' : 'About & Support',
            badge: '1.0.0',
            onTap: () => _navigateTo(SettingsSubPage.about),
          ),
        ]),
      ],
    );
  }

  // 2. AUDIO SUBPAGE
  Widget _buildAudioPage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('audio_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'إعدادات التشغيل والصوت' : 'Playback & Audio',
          onBack: () => _goBack(SettingsSubPage.main),
          icon: Icons.volume_up_outlined,
        ),
        _buildGroupCard(colors, [
          // Audio Frequency (432 Hz / 440 Hz)
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAr ? 'التردد الصوتي (Frequency)' : 'Audio Frequency',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildQualityChip(colors, '432Hz', '432 Hz'),
                    _buildQualityChip(colors, '440Hz', '440 Hz'),
                  ],
                ),
              ],
            ),
          ),
          // Environment Presets
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAr ? 'بيئة الصوت (Environment)' : 'Environment',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    {'id': 'normal', 'ar': 'عادي', 'en': 'Normal'},
                    {'id': 'room', 'ar': 'غرفة', 'en': 'Room'},
                    {'id': 'hall', 'ar': 'قاعة', 'en': 'Hall'},
                    {'id': 'stadium', 'ar': 'ملعب', 'en': 'Stadium'},
                    {'id': 'plate', 'ar': 'صفيحة', 'en': 'Plate'},
                    {'id': 'studio', 'ar': 'استوديو', 'en': 'Studio'},
                  ].map((preset) {
                    final isSelected = _equalizer.toLowerCase() == preset['id'];
                    final label = isAr ? preset['ar']! : preset['en']!;
                    return ChoiceChip(
                      label: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11,
                          color: isSelected ? Colors.white : colors.textMuted,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: AppTheme.primaryPurple,
                      backgroundColor: colors.surfaceLight,
                      onSelected: (val) {
                        setState(() => _equalizer = preset['id']!);
                        _persistAudioSettings();
                        NativeAudioBridge.instance.setEqualizerAndReverb(_equalizer, _reverbMultiplier);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          // 1. Speed Slider (السرعة) - right below Environment
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '×${_speedRate.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.accent,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(
                        isAr ? 'السرعة' : 'Speed',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () {
                          setState(() {
                            _speedRate = double.parse((_speedRate - 0.01).toStringAsFixed(2)).clamp(0.50, 1.50);
                          });
                          _persistAudioSettings();
                          NativeAudioBridge.instance.setSpeedAndQuality(_speedRate, _audioQuality);
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.surfaceLight,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: Icon(Icons.remove, size: 16, color: colors.textSecondary),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _speedRate,
                          min: 0.50,
                          max: 1.50,
                          activeColor: AppTheme.primaryPurple,
                          inactiveColor: colors.sliderInactive,
                          onChanged: (val) {
                            setState(() {
                              _speedRate = double.parse(val.toStringAsFixed(2));
                            });
                            _persistAudioSettings(immediate: false);
                            if (_canDispatchLiveAudio()) {
                              NativeAudioBridge.instance.setSpeedAndQuality(_speedRate, _audioQuality);
                            }
                          },
                          onChangeEnd: (_) {
                            _persistAudioSettings(immediate: true);
                            NativeAudioBridge.instance.setSpeedAndQuality(_speedRate, _audioQuality);
                          },
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          setState(() {
                            _speedRate = double.parse((_speedRate + 0.01).toStringAsFixed(2)).clamp(0.50, 1.50);
                          });
                          _persistAudioSettings();
                          NativeAudioBridge.instance.setSpeedAndQuality(_speedRate, _audioQuality);
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.surfaceLight,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: Icon(Icons.add, size: 16, color: colors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 2. Reverb Slider (الصدى) - right below Speed
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '×${_reverbMultiplier.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.accent,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Text(
                        isAr ? 'الصدى' : 'Reverb',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () {
                          setState(() => _reverbMultiplier = double.parse((_reverbMultiplier - 0.01).toStringAsFixed(2)).clamp(0.0, 2.0));
                          _persistAudioSettings();
                          NativeAudioBridge.instance.setEqualizerAndReverb(_equalizer, _reverbMultiplier);
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.surfaceLight,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: Icon(Icons.remove, size: 16, color: colors.textSecondary),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _reverbMultiplier,
                          min: 0.0,
                          max: 2.0,
                          activeColor: AppTheme.primaryPurple,
                          inactiveColor: colors.sliderInactive,
                          onChanged: (val) {
                            setState(() => _reverbMultiplier = double.parse(val.toStringAsFixed(2)));
                            _persistAudioSettings(immediate: false);
                            if (_canDispatchLiveAudio()) {
                              NativeAudioBridge.instance.setEqualizerAndReverb(_equalizer, _reverbMultiplier);
                            }
                          },
                          onChangeEnd: (_) {
                            _persistAudioSettings(immediate: true);
                            NativeAudioBridge.instance.setEqualizerAndReverb(_equalizer, _reverbMultiplier);
                          },
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          setState(() => _reverbMultiplier = double.parse((_reverbMultiplier + 0.01).toStringAsFixed(2)).clamp(0.0, 2.0));
                          _persistAudioSettings();
                          NativeAudioBridge.instance.setEqualizerAndReverb(_equalizer, _reverbMultiplier);
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.surfaceLight,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: Icon(Icons.add, size: 16, color: colors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // SoundAlive-inspired 9-Band Vertical Graphic Equalizer (المعادل الصوتي)
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              isAr ? 'المعادل الصوتي (Equalizer)' : 'Equalizer',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                            ),
                          ),
                          if (_activeEqBandIdx != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryPurple.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${_eqFreqLabels[_activeEqBandIdx!]} · ${_activeEqBands[_activeEqBandIdx!] > 0 ? '+' : ''}${_activeEqBands[_activeEqBandIdx!].toStringAsFixed(1)} dB',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: colors.accent,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        final clean = List<double>.filled(9, 0.0);
                        setState(() {
                          _customEqBands = clean;
                          _eqProfile = 'normal';
                        });
                        _persistAudioSettings();
                        NativeAudioBridge.instance.setManualEqualizer(clean);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: colors.surfaceLight,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.border),
                        ),
                      ),
                      child: Text(
                        isAr ? 'إعادة ضبط' : 'Reset',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: colors.accent),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    {'id': 'normal', 'ar': 'عادي', 'en': 'Normal'},
                    {'id': 'pop', 'ar': 'البوب', 'en': 'Pop'},
                    {'id': 'classic', 'ar': 'كلاسيك', 'en': 'Classic'},
                    {'id': 'jazz', 'ar': 'الجاز', 'en': 'Jazz'},
                    {'id': 'rock', 'ar': 'الروك', 'en': 'Rock'},
                    {'id': 'custom', 'ar': 'مخصص', 'en': 'Custom'},
                  ].map((profile) {
                    final isSelected = _eqProfile == profile['id'];
                    return ChoiceChip(
                      label: Text(
                        isAr ? profile['ar']! : profile['en']!,
                        style: TextStyle(
                          fontSize: 11,
                          color: isSelected ? Colors.white : colors.textMuted,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor: AppTheme.primaryPurple,
                      backgroundColor: colors.surfaceLight,
                      onSelected: (_) {
                        setState(() => _eqProfile = profile['id']!);
                        _persistAudioSettings();
                        NativeAudioBridge.instance.setManualEqualizer(_activeEqBands);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: RepaintBoundary(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 12, 8, 10),
                      decoration: BoxDecoration(
                        color: colors.surfaceLight.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.border),
                      ),
                      child: SizedBox(
                        height: 158,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    bottom: 22,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [12, 6, 0, -6, -12].map((lvl) {
                                        return Divider(
                                          height: 1,
                                          thickness: lvl == 0 ? 1.2 : 0.7,
                                          color: lvl == 0
                                              ? AppTheme.primaryPurple.withOpacity(0.4)
                                              : colors.border,
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  Row(
                                    children: List.generate(_eqFreqLabels.length, (idx) {
                                      final db = _activeEqBands[idx];
                                      final ratio = ((db + 12.0) / 24.0).clamp(0.0, 1.0);
                                      final isActive = _activeEqBandIdx == idx;

                                      void updateFromLocalY(double dy, double height, {bool liveOnly = true}) {
                                        final safeHeight = height > 1.0 ? height : 120.0;
                                        final clamped = ((safeHeight - dy) / safeHeight).clamp(0.0, 1.0);
                                        final rawDb = -12.0 + clamped * 24.0;
                                        final snapped = ((rawDb * 2).round() / 2.0).clamp(-12.0, 12.0);
                                        final updated = List<double>.from(_activeEqBands);
                                        updated[idx] = snapped;
                                        setState(() {
                                          _customEqBands = updated;
                                          _eqProfile = 'custom';
                                          _activeEqBandIdx = idx;
                                        });
                                        _persistAudioSettings(immediate: !liveOnly);
                                        if (_canDispatchLiveAudio(force: !liveOnly)) {
                                          NativeAudioBridge.instance.setManualEqualizer(updated);
                                        }
                                      }

                                      return Expanded(
                                        child: Column(
                                          children: [
                                            Expanded(
                                              child: LayoutBuilder(
                                                builder: (context, constraints) {
                                                  final h = constraints.maxHeight;
                                                  final safeSpan = (h - 14.0) > 0 ? (h - 14.0) : 0.0;
                                                  return GestureDetector(
                                                    behavior: HitTestBehavior.opaque,
                                                    onVerticalDragStart: (d) => updateFromLocalY(d.localPosition.dy, h, liveOnly: true),
                                                    onVerticalDragUpdate: (d) => updateFromLocalY(d.localPosition.dy, h, liveOnly: true),
                                                    onVerticalDragEnd: (_) {
                                                      setState(() => _activeEqBandIdx = null);
                                                      _persistAudioSettings(immediate: true);
                                                      NativeAudioBridge.instance.setManualEqualizer(_activeEqBands);
                                                    },
                                                    onTapDown: (d) => updateFromLocalY(d.localPosition.dy, h, liveOnly: false),
                                                    onTapUp: (_) => setState(() => _activeEqBandIdx = null),
                                                    child: Stack(
                                                      alignment: Alignment.center,
                                                      children: [
                                                        Container(
                                                          width: 3,
                                                          height: h,
                                                          decoration: BoxDecoration(
                                                            color: colors.sliderInactive,
                                                            borderRadius: BorderRadius.circular(2),
                                                          ),
                                                          child: Align(
                                                            alignment: Alignment.bottomCenter,
                                                            child: FractionallySizedBox(
                                                              heightFactor: ratio,
                                                              child: Container(
                                                                decoration: BoxDecoration(
                                                                  gradient: const LinearGradient(
                                                                    begin: Alignment.bottomCenter,
                                                                    end: Alignment.topCenter,
                                                                    colors: [AppTheme.primaryPurple, Color(0xFFC084FC)],
                                                                  ),
                                                                  borderRadius: BorderRadius.circular(2),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        Positioned(
                                                          bottom: (ratio * safeSpan).clamp(0.0, safeSpan),
                                                          child: AnimatedScale(
                                                            scale: isActive ? 1.22 : 1.0,
                                                            duration: const Duration(milliseconds: 90),
                                                            child: Container(
                                                              width: 14,
                                                              height: 14,
                                                              decoration: BoxDecoration(
                                                                color: AppTheme.primaryPurple,
                                                                shape: BoxShape.circle,
                                                                border: Border.all(color: Colors.white, width: 2),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              _eqFreqLabels[idx],
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: isActive ? colors.accent : colors.textMuted,
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 4, bottom: 20),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('+12dB', style: TextStyle(fontSize: 9, color: colors.textMuted, fontFamily: 'monospace')),
                                  Text('0dB', style: TextStyle(fontSize: 9, color: colors.textMuted, fontFamily: 'monospace')),
                                  Text('-12dB', style: TextStyle(fontSize: 9, color: colors.textMuted, fontFamily: 'monospace')),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Sleep Timer
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isAr ? 'مؤقت النوم (Sleep Timer)' : 'Sleep Timer',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colors.textPrimary),
                    ),
                    Text(
                      _sleepTimer == null ? (isAr ? 'متوقف' : 'Off') : '$_sleepTimer min',
                      style: TextStyle(fontSize: 12, color: colors.accent, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [null, 15, 30, 45, 60].map((mins) {
                    final isSelected = _sleepTimer == mins;
                    final label = mins == null ? (isAr ? 'إيقاف' : 'Off') : '$mins min';
                    return ChoiceChip(
                      label: Text(
                        label,
                        style: TextStyle(fontSize: 11, color: isSelected ? Colors.white : colors.textMuted),
                      ),
                      selected: isSelected,
                      selectedColor: AppTheme.primaryPurple,
                      backgroundColor: colors.surfaceLight,
                      onSelected: (val) {
                        setState(() => _sleepTimer = mins);
                        NativeAudioBridge.instance.setSleepTimer(mins);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ]),
      ],
    );
  }

  // 3. STORAGE SUBPAGE
  Widget _buildStoragePage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('storage_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'التخزين والبيانات' : 'Storage & Data',
          onBack: () => _goBack(SettingsSubPage.main),
          icon: Icons.sd_storage_outlined,
        ),
        _buildGroupCard(colors, [
          ListTile(
            leading: Icon(Icons.download_done, color: colors.accent),
            title: Text(
              isAr ? 'الصوتيات المحلية والكاش' : 'Local Audio & Cache',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
            ),
            subtitle: Text(
              isAr
                  ? '${widget.localTracksCount} ملف محلي · ${_cacheStats.cachedFiles} ملف كاش مؤقت'
                  : '${widget.localTracksCount} device files · ${_cacheStats.cachedFiles} cached files',
              style: TextStyle(fontSize: 10, color: colors.textMuted),
            ),
            trailing: Text(
              _cacheStats.formattedSize,
              style: TextStyle(fontSize: 11, color: colors.accent, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
            ),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: colors.accent),
            title: Text(
              isAr ? 'مسح ذاكرة التخزين المؤقت' : 'Clear Audio Cache',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
            ),
            subtitle: Text(
              _cacheCleared
                  ? (isAr ? 'تم تفريغ الكاش بنجاح ✓' : 'Cache cleared successfully ✓')
                  : (isAr ? 'تفريغ مساحة الهاتف المؤقتة (${_cacheStats.formattedSize})' : 'Free temporary cache (${_cacheStats.formattedSize})'),
              style: TextStyle(fontSize: 10, color: colors.textMuted),
            ),
            trailing: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryPurple.withOpacity(0.18),
                foregroundColor: colors.textPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                await NativeAudioBridge.instance.clearAudioCache();
                await _refreshCacheStats();
                if (!mounted) return;
                setState(() => _cacheCleared = true);
                Future.delayed(const Duration(seconds: 2), () {
                  if (mounted) setState(() => _cacheCleared = false);
                });
              },
              child: Text(_cacheCleared ? (isAr ? 'تم ✓' : 'Cleared ✓') : (isAr ? 'مسح' : 'Clear'), style: const TextStyle(fontSize: 11)),
            ),
          ),
          _buildSwitchRow(
            colors: colors,
            icon: Icons.wifi,
            title: isAr ? 'توفير البيانات (Data Saver)' : 'Cellular Data Saver',
            subtitle: isAr ? 'تقليل الاستهلاك عند الاتصال بـ 4G/5G' : 'Stream at lower bitrate on mobile',
            value: _dataSaver,
            onChanged: (val) {
              setState(() => _dataSaver = val);
              _persistAudioSettings();
            },
          ),
        ]),
      ],
    );
  }

  // 4. APPEARANCE SUBPAGE (Follows phone system theme & language by default, or manual Light / Dark / AR / EN)
  Widget _buildAppearancePage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('appearance_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'المظهر والعرض' : 'Appearance & Display',
          onBack: () => _goBack(SettingsSubPage.main),
          icon: colors.isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
        ),
        _buildGroupCard(colors, [
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isAr ? 'لون المظهر (Theme)' : 'App Theme',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                    ),
                    Text(
                      widget.themePreference == 'system'
                          ? (isAr
                              ? 'تلقائي (${colors.isDark ? 'داكن' : 'فاتح'})'
                              : 'Auto (${colors.isDark ? 'Dark' : 'Light'})')
                          : (widget.themePreference == 'light'
                              ? (isAr ? 'فاتح' : 'Light')
                              : (isAr ? 'داكن' : 'Dark')),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: colors.accent),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildPreferenceChip(
                      colors: colors,
                      selected: widget.themePreference == 'system',
                      label: isAr ? 'النظام' : 'System',
                      icon: Icons.smartphone_rounded,
                      onTap: () => widget.onThemePreferenceChanged('system'),
                    ),
                    const SizedBox(width: 8),
                    _buildPreferenceChip(
                      colors: colors,
                      selected: widget.themePreference == 'light',
                      label: isAr ? 'فاتح' : 'Light',
                      icon: Icons.light_mode_rounded,
                      onTap: () => widget.onThemePreferenceChanged('light'),
                    ),
                    const SizedBox(width: 8),
                    _buildPreferenceChip(
                      colors: colors,
                      selected: widget.themePreference == 'dark',
                      label: isAr ? 'داكن' : 'Dark',
                      icon: Icons.dark_mode_rounded,
                      onTap: () => widget.onThemePreferenceChanged('dark'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isAr ? 'لغة التطبيق (Language)' : 'App Language',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
                    ),
                    Text(
                      widget.languagePreference == 'system'
                          ? (isAr
                              ? 'تلقائي (${isAr ? 'العربية' : 'EN'})'
                              : 'Auto (${isAr ? 'AR' : 'EN'})')
                          : (widget.languagePreference == 'ar' ? 'العربية' : 'English'),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: colors.accent),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildPreferenceChip(
                      colors: colors,
                      selected: widget.languagePreference == 'system',
                      label: isAr ? 'النظام' : 'System',
                      onTap: () => widget.onLanguagePreferenceChanged('system'),
                    ),
                    const SizedBox(width: 8),
                    _buildPreferenceChip(
                      colors: colors,
                      selected: widget.languagePreference == 'ar',
                      label: 'العربية',
                      onTap: () => widget.onLanguagePreferenceChanged('ar'),
                    ),
                    const SizedBox(width: 8),
                    _buildPreferenceChip(
                      colors: colors,
                      selected: widget.languagePreference == 'en',
                      label: 'English',
                      onTap: () => widget.onLanguagePreferenceChanged('en'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ]),
      ],
    );
  }

  // 5. NOTIFICATIONS SUBPAGE
  Widget _buildNotificationsPage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('notifications_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'الإشعارات والخصوصية' : 'Notifications & Privacy',
          onBack: () => _goBack(SettingsSubPage.main),
          icon: Icons.notifications_none,
        ),
        _buildGroupCard(colors, [
          _buildSwitchRow(
            colors: colors,
            icon: Icons.notifications_active_outlined,
            title: isAr ? 'إشعارات الإصدارات الجديدة' : 'New Release Alerts',
            subtitle: isAr ? 'تنبيهات عند صدور ألبومات لفنانيك' : 'Notify when favourite artists drop songs',
            value: _newReleases,
            onChanged: (val) {
              setState(() => _newReleases = val);
              _persistAudioSettings();
            },
          ),
          _buildSwitchRow(
            colors: colors,
            icon: Icons.lock_outline,
            title: isAr ? 'الخصوصية ومشاركة النشاط' : 'Listening Activity Privacy',
            subtitle: isAr ? 'مشاركة ما تستمع إليه مع الأصدقاء' : 'Broadcast currently playing track',
            value: _privacyActivity,
            onChanged: (val) {
              setState(() => _privacyActivity = val);
              _persistAudioSettings();
            },
          ),
        ]),
      ],
    );
  }

  // 6. ABOUT & SUPPORT SUBPAGE
  Widget _buildAboutPage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('about_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'الدعم وحول التطبيق' : 'About & Support',
          onBack: () => _goBack(SettingsSubPage.main),
          icon: Icons.info_outline,
        ),
        _buildGroupCard(colors, [
          ListTile(
            leading: Icon(Icons.info_outline, color: colors.accent),
            title: Text(
              isAr ? 'رقم الإصدار (App Version)' : 'App Version',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary),
            ),
            subtitle: Text('Viorik • Clean Architecture', style: TextStyle(fontSize: 10, color: colors.textMuted)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.primaryPurple.withOpacity(0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.primaryPurple),
              ),
              child: Text(
                '1.0.0',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.textPrimary, fontFamily: 'monospace'),
              ),
            ),
          ),
          _buildNavRow(
            colors: colors,
            icon: Icons.shield_outlined,
            title: isAr ? 'سياسة الخصوصية' : 'Privacy Policy',
            onTap: () => _navigateTo(SettingsSubPage.privacy),
          ),
          _buildNavRow(
            colors: colors,
            icon: Icons.gavel_outlined,
            title: isAr ? 'شروط الاستخدام' : 'Terms of Service',
            onTap: () => _navigateTo(SettingsSubPage.terms),
          ),
          _buildNavRow(
            colors: colors,
            icon: Icons.help_outline,
            title: isAr ? 'اتصل بنا / الإبلاغ عن مشكلة' : 'Contact Support',
            onTap: () => _navigateTo(SettingsSubPage.support),
          ),
        ]),
      ],
    );
  }

  // 7. PRIVACY POLICY DEDICATED PAGE
  Widget _buildPrivacyPolicyPage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('privacy_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'سياسة الخصوصية' : 'Privacy Policy',
          onBack: () => _goBack(SettingsSubPage.about),
          icon: Icons.shield_outlined,
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surface.withOpacity(0.96),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAr ? '1. حماية الملفات الصوتية المحلية' : '1. Local Audio Files Protection',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'جميع المقاطع والملفات التي تستوردها من هاتفك تبقى مخزنة محلياً بنسبة 100%. لا يتم رفع أي ملف إلى أي سيرفر خارجي.'
                    : 'All audio files imported from your device remain 100% on your local storage and are never uploaded.',
                style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.5),
              ),
              Divider(height: 24, color: colors.divider),
              Text(
                isAr ? '2. عدم تتبع نشاط الاستماع' : '2. Zero Behavioral Tracking',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'نحن لا نبيع بياناتك الإعلانية ولا نتتبع سجل أغانيك، ومشاركة النشاط اختيارية تماماً.'
                    : 'We do not sell advertising telemetry or track your audio history.',
                style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.5),
              ),
              Divider(height: 24, color: colors.divider),
              Text(
                isAr ? '3. أمان اشتراكات VIP (\$2)' : '3. Secure VIP Pass Billing (\$2)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'معاملات الترقية تتم عبر نظام الدفع الرسمي لـ Google Play و Apple App Store دون حفظ أرقام بطاقات ائتمانية على خوادمنا.'
                    : 'Purchases are processed securely via Google Play Billing and Apple StoreKit; no card details are stored by Viorik.',
                style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.5),
              ),
              Divider(height: 24, color: colors.divider),
              Text(
                isAr ? '4. التواصل وحذف البيانات' : '4. Contact & Support',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'لأي استفسار بخصوص الخصوصية أو حذف أي بيانات تواصل معنا على: viorik.audio@outlook.sa'
                    : 'For privacy inquiries or support requests, contact Viorik at: viorik.audio@outlook.sa',
                style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // 8. TERMS OF SERVICE DEDICATED PAGE
  Widget _buildTermsPage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('terms_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'شروط الاستخدام' : 'Terms of Service',
          onBack: () => _goBack(SettingsSubPage.about),
          icon: Icons.gavel_outlined,
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surface.withOpacity(0.96),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAr ? '1. شروط عضوية Viorik VIP (\$2 شهرياً)' : '1. Viorik VIP Pass Conditions (\$2/mo)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'يُدار الاشتراك (viorik_vip_monthly) عبر متجر Google Play أو Apple App Store، ويتجدد تلقائياً ما لم يتم إلغاؤه قبل 24 ساعة من نهاية الفترة عبر إعدادات المتجر.'
                    : 'Subscriptions (viorik_vip_monthly) are billed by Google Play or Apple App Store and auto-renew unless canceled 24h before renewal in store settings.',
                style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.5),
              ),
              Divider(height: 24, color: colors.divider),
              Text(
                isAr ? '2. الترخيص والملكية الفكرية' : '2. Personal License & Intellectual Property',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.accent),
              ),
              const SizedBox(height: 4),
              Text(
                isAr
                    ? 'التطبيق مخصص للاستماع الشخصي غير التجاري. أنت مسؤول عن حقوق الملفات الصوتية المحلية التي تشغلها. للتواصل: viorik.audio@outlook.sa'
                    : 'Viorik is licensed for personal non-commercial playback. Users are responsible for rights to their local audio files. Contact: viorik.audio@outlook.sa',
                style: TextStyle(fontSize: 11, color: colors.textSecondary, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // 9. CONTACT SUPPORT DEDICATED PAGE
  Widget _buildSupportPage(bool isAr, AppColors colors) {
    return ListView(
      key: const ValueKey('support_page'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 128),
      children: [
        _buildSubpageHeader(
          colors: colors,
          title: isAr ? 'اتصل بنا / الإبلاغ عن مشكلة' : 'Contact Support',
          onBack: () => _goBack(SettingsSubPage.about),
          icon: Icons.help_outline,
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surface.withOpacity(0.96),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.border),
          ),
          child: _supportSent
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24.0),
                    child: Column(
                      children: [
                        Icon(Icons.check_circle_outline, color: colors.accent, size: 48),
                        const SizedBox(height: 12),
                        Text(
                          isAr ? 'تم استلام تذكرتك بنجاح!' : 'Ticket Received Successfully!',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: colors.textPrimary),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(isAr ? 'الموضوع:' : 'Subject:', style: TextStyle(fontSize: 11, color: colors.accent, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _subjectController,
                      style: TextStyle(fontSize: 12, color: colors.textPrimary),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: colors.background,
                        hintText: isAr ? 'عنوان المشكلة أو الاقتراح...' : 'Subject...',
                        hintStyle: TextStyle(color: colors.textMuted, fontSize: 11),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: colors.border)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(isAr ? 'التفاصيل:' : 'Details:', style: TextStyle(fontSize: 11, color: colors.accent, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _messageController,
                      maxLines: 4,
                      style: TextStyle(fontSize: 12, color: colors.textPrimary),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: colors.background,
                        hintText: isAr ? 'اشرح بالتفصيل ما الذي حدث...' : 'Describe the issue in detail...',
                        hintStyle: TextStyle(color: colors.textMuted, fontSize: 11),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: colors.border)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryPurple,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          final subject = _subjectController.text.trim();
                          final body = _messageController.text.trim();
                          if (subject.isEmpty) return;

                          final mailUri = Uri(
                            scheme: 'mailto',
                            path: 'viorik.audio@outlook.sa',
                            queryParameters: {
                              'subject': subject,
                              'body': body.isNotEmpty ? body : subject,
                            },
                          );

                          bool launched = false;
                          try {
                            if (await canLaunchUrl(mailUri)) {
                              launched = await launchUrl(
                                mailUri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          } catch (_) {}

                          if (!launched) {
                            await Clipboard.setData(
                              ClipboardData(
                                text: 'To: viorik.audio@outlook.sa\nSubject: $subject\n\n$body',
                              ),
                            );
                          }

                          if (!mounted) return;
                          _subjectController.clear();
                          _messageController.clear();
                          setState(() => _supportSent = true);
                          Future.delayed(const Duration(seconds: 2), () {
                            if (mounted) {
                              setState(() {
                                _supportSent = false;
                              });
                              _setSubPage(SettingsSubPage.about);
                            }
                          });
                        },
                        child: Text(isAr ? 'إرسال التذكرة' : 'Submit Ticket', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  // WIDGET HELPERS
  Widget _buildSubpageHeader({
    required AppColors colors,
    required String title,
    required VoidCallback onBack,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: onBack,
            icon: Icon(Icons.arrow_back, size: 16, color: colors.accent),
            label: Text(widget.isArabic ? 'رجوع' : 'Back', style: TextStyle(color: colors.accent, fontSize: 12)),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppTheme.primaryPurple.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.border),
                ),
                child: Icon(icon, color: colors.accent, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: colors.textPrimary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroupCard(AppColors colors, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface.withOpacity(0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: List.generate(children.length, (index) {
          final isLast = index == children.length - 1;
          return Column(
            children: [
              children[index],
              if (!isLast) Divider(height: 1, color: colors.divider),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildNavRow({
    required AppColors colors,
    required IconData icon,
    required String title,
    String? subtitle,
    String? badge,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppTheme.primaryPurple.withOpacity(0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Icon(icon, color: colors.accent, size: 16),
      ),
      title: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary)),
      subtitle: subtitle != null && subtitle.isNotEmpty
          ? Text(subtitle, style: TextStyle(fontSize: 10, color: colors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis)
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: AppTheme.primaryPurple.withOpacity(0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.border),
              ),
              child: Text(badge, style: TextStyle(fontSize: 10, color: colors.textSecondary, fontFamily: 'monospace')),
            ),
          Icon(Icons.chevron_right, color: colors.textMuted, size: 20),
        ],
      ),
    );
  }

  Widget _buildSwitchRow({
    required AppColors colors,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return ListTile(
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: AppTheme.primaryPurple.withOpacity(0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Icon(icon, color: colors.accent, size: 16),
      ),
      title: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: colors.textPrimary)),
      subtitle: Text(subtitle, style: TextStyle(fontSize: 10, color: colors.textMuted)),
      trailing: Switch(
        value: value,
        activeColor: AppTheme.primaryPurple,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildQualityChip(AppColors colors, String id, String label) {
    final selected = _audioQuality == id;
    return GestureDetector(
      onTap: () {
        setState(() => _audioQuality = id);
        _persistAudioSettings();
        NativeAudioBridge.instance.setSpeedAndQuality(_speedRate, _audioQuality);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryPurple : colors.surfaceLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? AppTheme.primaryPurple : colors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: selected ? Colors.white : colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildPreferenceChip({
    required AppColors colors,
    required bool selected,
    required String label,
    IconData? icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.primaryPurple : colors.surfaceLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? AppTheme.primaryPurple : colors.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: selected ? Colors.white : colors.textSecondary,
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: selected ? Colors.white : colors.textSecondary,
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
