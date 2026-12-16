import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../services/supabase_config.dart';
import '../theme/app_theme.dart';

/// صوت جاهز يرفعه المالك مرة وحدة من لوحة التحكم (جدول audio_presets،
/// المرحلة 6 من إصلاحات الأمان)، ويختار منه صاحب الدعوة بدل ما يرفع ملفه.
class AudioPreset {
  final String id;
  final String name;
  final String url;
  final int sort;
  final bool active;

  const AudioPreset({required this.id, required this.name, required this.url, required this.sort, required this.active});

  factory AudioPreset.fromJson(Map<String, dynamic> json) => AudioPreset(
        id: json['id'] as String,
        name: (json['name'] as String?)?.trim().isNotEmpty == true ? (json['name'] as String).trim() : 'صوت بدون اسم',
        url: json['url'] as String,
        sort: (json['sort'] as num?)?.toInt() ?? 0,
        active: json['active'] as bool? ?? true,
      );
}

class AudioPresetService {
  AudioPresetService._();

  /// الأصوات الظاهرة لأصحاب الدعوات. لو الجدول لسه ما انضاف (المرحلة 6 ما
  /// اشتغلت) أو صار خطأ، ترجع قائمة فاضية بدل ما تطيح الشاشة.
  static Future<List<AudioPreset>> loadActive() async {
    try {
      final rows = await supabase
          .from('audio_presets')
          .select('id, name, url, sort, active')
          .eq('active', true)
          .order('sort')
          .order('created_at');
      return (rows as List).cast<Map<String, dynamic>>().map(AudioPreset.fromJson).toList();
    } catch (e) {
      debugPrint('audio presets load failed: $e');
      return [];
    }
  }

  /// كل الأصوات (للأدمن)، ترمي الخطأ عشان شاشة الأدمن توضحه.
  static Future<List<AudioPreset>> loadAll() async {
    final rows = await supabase
        .from('audio_presets')
        .select('id, name, url, sort, active')
        .order('sort')
        .order('created_at');
    return (rows as List).cast<Map<String, dynamic>>().map(AudioPreset.fromJson).toList();
  }
}

/// نافذة سفلية لاختيار الموسيقى الخلفية من الأصوات الجاهزة، مع زر سماع
/// لكل صوت. ترجع رابط الصوت المختار، أو null لو قفلها بدون اختيار.
/// [currentPath] الصوت الحالي بالدعوة: لو كان ملف خاص قديم (مو من
/// القائمة) يظهر بأول القائمة عشان صاحب الدعوة يعرف إنه باقي كما هو.
Future<String?> showAudioPresetPicker(BuildContext context, {String? currentPath}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AudioPresetSheet(currentPath: currentPath),
  );
}

class _AudioPresetSheet extends StatefulWidget {
  final String? currentPath;
  const _AudioPresetSheet({this.currentPath});

  @override
  State<_AudioPresetSheet> createState() => _AudioPresetSheetState();
}

class _AudioPresetSheetState extends State<_AudioPresetSheet> {
  final _player = AudioPlayer();
  List<AudioPreset>? _presets;
  String? _playingUrl;

  @override
  void initState() {
    super.initState();
    AudioPresetService.loadActive().then((list) {
      if (mounted) setState(() => _presets = list);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingUrl = null);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay(String url) async {
    try {
      if (_playingUrl == url) {
        await _player.stop();
        if (mounted) setState(() => _playingUrl = null);
        return;
      }
      await _player.stop();
      if (mounted) setState(() => _playingUrl = url);
      await _player.play(UrlSource(url));
    } catch (_) {
      if (mounted) {
        setState(() => _playingUrl = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تشغيل الصوت')));
      }
    }
  }

  Widget _tile({required String title, String? subtitle, required String url, required bool selected, VoidCallback? onTap}) {
    final playing = _playingUrl == url;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: IconButton(
        tooltip: playing ? 'إيقاف' : 'سماع',
        icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded, color: AppColors.blueDeep),
        onPressed: () => _togglePlay(url),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: subtitle == null ? null : Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: selected ? const Icon(Icons.check_circle_rounded, color: AppColors.blueDeep) : null,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final presets = _presets;
    final current = (widget.currentPath ?? '').trim();
    final currentIsCustom = current.isNotEmpty && presets != null && !presets.any((p) => p.url == current);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('اختيار الموسيقى الخلفية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              const Text('الصوت يشتغل للضيف بس لما يفتح الدعوة بالضغط', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 12),
              if (presets == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (currentIsCustom)
                        _tile(
                          title: 'الصوت الحالي لهذه الدعوة',
                          subtitle: 'باقي كما هو لين تختار صوت ثاني',
                          url: current,
                          selected: true,
                          onTap: () => Navigator.pop(context),
                        ),
                      if (presets.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Text('ما فيه أصوات جاهزة حالياً، جرّب لاحقاً.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
                        )
                      else
                        for (final p in presets)
                          _tile(
                            title: p.name,
                            url: p.url,
                            selected: p.url == current,
                            onTap: () => Navigator.pop(context, p.url),
                          ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
