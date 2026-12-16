import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/storage_service.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/audio_preset_picker.dart';

/// "الأصوات الجاهزة": المالك يرفع هنا الأصوات اللي يختار منها أصحاب
/// الدعوات (بدل ما كل واحد يرفع ملفه). الملف ينحفظ بنفس مخزن الصور
/// والفيديو (R2 - مجلد audio)، وبياناته بجدول audio_presets (المرحلة 6).
///
/// - إخفاء صوت: ما يظهر بالقائمة للدعوات الجديدة، والدعوات اللي اختارته
///   يبقى صوتها شغّال.
/// - حذف صوت: يحذف الملف نفسه بس لو ما فيه أي دعوة أو قالب يستخدمه، وإلا
///   يحذف الاسم من القائمة ويترك الملف عشان الدعوات اللي تستخدمه.
class AdminAudioPresetsScreen extends StatefulWidget {
  const AdminAudioPresetsScreen({super.key});

  @override
  State<AdminAudioPresetsScreen> createState() => _AdminAudioPresetsScreenState();
}

class _AdminAudioPresetsScreenState extends State<AdminAudioPresetsScreen> {
  final _player = AudioPlayer();
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<AudioPreset> _presets = [];
  String? _playingUrl;

  @override
  void initState() {
    super.initState();
    _load();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingUrl = null);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AudioPresetService.loadAll();
      if (!mounted) return;
      setState(() {
        _presets = list;
        _loading = false;
      });
    } catch (e) {
      debugPrint('admin audio presets load failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الأصوات. تأكد إن ملف التحديث (المرحلة 6) انشغّل بقاعدة البيانات.';
      });
    }
  }

  Future<String?> _askName({String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم الصوت'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(hintText: 'مثال: زفة هادئة'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.pop(ctx, name);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    if (_busy) return;
    try {
      final files = await FilePicker.pickFiles(type: FileType.audio);
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      final problem = StorageService.checkFile(bucket: 'audio', fileName: file.name, sizeBytes: bytes.length);
      if (problem != null) {
        _snack(problem);
        return;
      }
      if (!mounted) return;
      final suggested = file.name.contains('.') ? file.name.substring(0, file.name.lastIndexOf('.')) : file.name;
      final name = await _askName(initial: suggested);
      if (name == null || !mounted) return;

      setState(() => _busy = true);
      final url = await StorageService.uploadBytes(bytes, file.name, bucket: 'audio');
      final nextSort = _presets.isEmpty ? 1 : _presets.map((p) => p.sort).reduce((a, b) => a > b ? a : b) + 1;
      await supabase.from('audio_presets').insert({'name': name, 'url': url, 'sort': nextSort, 'active': true});
      _snack('تمت إضافة الصوت');
      await _load();
    } catch (e) {
      debugPrint('add audio preset failed: $e');
      _snack(StorageService.userMessage(e) ?? 'تعذّرت إضافة الصوت، حاول مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(AudioPreset p) async {
    final name = await _askName(initial: p.name);
    if (name == null || name == p.name) return;
    await _update(p, {'name': name});
  }

  Future<void> _update(AudioPreset p, Map<String, dynamic> values) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await supabase.from('audio_presets').update(values).eq('id', p.id);
      await _load();
    } catch (e) {
      debugPrint('update audio preset failed: $e');
      _snack('تعذّر الحفظ، حاول مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يبدّل ترتيب صوتين متجاورين.
  Future<void> _move(int index, int delta) async {
    final other = index + delta;
    if (_busy || other < 0 || other >= _presets.length) return;
    final a = _presets[index];
    final b = _presets[other];
    setState(() => _busy = true);
    try {
      // لو الترتيب متساوي (أصوات قديمة) نعطيهم أرقام مختلفة.
      final sa = a.sort == b.sort ? other + 1 : b.sort;
      final sb = a.sort == b.sort ? index + 1 : a.sort;
      await supabase.from('audio_presets').update({'sort': sa}).eq('id', a.id);
      await supabase.from('audio_presets').update({'sort': sb}).eq('id', b.id);
      await _load();
    } catch (e) {
      debugPrint('reorder audio preset failed: $e');
      _snack('تعذّر تغيير الترتيب');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _isUsedSomewhere(String url) async {
    final inv = await supabase.from('invitations').select('id').eq('draft_json->>backgroundAudioPath', url).limit(1);
    if ((inv as List).isNotEmpty) return true;
    final tpl = await supabase.from('templates').select('id').eq('draft_json->>backgroundAudioPath', url).limit(1);
    return (tpl as List).isNotEmpty;
  }

  Future<void> _delete(AudioPreset p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الصوت؟'),
        content: Text('بينحذف "${p.name}" من القائمة. الدعوات اللي اختارته يبقى صوتها شغّال.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true || _busy) return;
    setState(() => _busy = true);
    try {
      // نتأكد قبل حذف الصف: لو تعذّر الفحص نخلي الملف (الأسلم).
      bool used = true;
      try {
        used = await _isUsedSomewhere(p.url);
      } catch (e) {
        debugPrint('audio usage check failed: $e');
      }
      await supabase.from('audio_presets').delete().eq('id', p.id);
      if (!used) {
        try {
          await StorageService.deletePublicUrl(p.url, bucket: 'audio');
        } catch (e) {
          debugPrint('audio file delete failed: $e');
        }
      }
      if (_playingUrl == p.url) await _player.stop();
      _snack('تم حذف الصوت');
      await _load();
    } catch (e) {
      debugPrint('delete audio preset failed: $e');
      _snack('تعذّر الحذف، حاول مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePlay(String url) async {
    try {
      await _player.stop();
      if (_playingUrl == url) {
        setState(() => _playingUrl = null);
        return;
      }
      setState(() => _playingUrl = url);
      await _player.play(UrlSource(url));
    } catch (_) {
      if (mounted) setState(() => _playingUrl = null);
      _snack('تعذّر تشغيل الصوت');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأصوات الجاهزة')),
      floatingActionButton: _error == null && !_loading
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _add,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.library_music_outlined),
              label: const Text('إضافة صوت'),
            )
          : null,
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    children: [
                      const Text(
                        'ملف MP3 مدته من 30 إلى 60 ثانية وحجمه أقل من 1 ميقا يكفي. '
                        'الصوت ما يتحمّل للضيف إلا لما يفتح الدعوة.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textDark),
                      ),
                      const SizedBox(height: 12),
                      if (_presets.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 60),
                          child: Text('ما فيه أصوات بعد.\nاضغط "إضافة صوت" بالأسفل.', textAlign: TextAlign.center),
                        ),
                      for (var i = 0; i < _presets.length; i++) _tile(i),
                    ],
                  ),
      ),
    );
  }

  Widget _tile(int i) {
    final p = _presets[i];
    final playing = _playingUrl == p.url;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            IconButton(
              tooltip: playing ? 'إيقاف' : 'سماع',
              icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded, color: AppColors.blueDeep),
              onPressed: () => _togglePlay(p.url),
            ),
            Expanded(
              child: InkWell(
                onTap: () => _rename(p),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(p.active ? 'ظاهر لأصحاب الدعوات' : 'مخفي', style: TextStyle(fontSize: 12, color: p.active ? AppColors.blueDeep : AppColors.textMuted)),
                  ],
                ),
              ),
            ),
            Switch(value: p.active, onChanged: _busy ? null : (v) => _update(p, {'active': v})),
            PopupMenuButton<String>(
              tooltip: 'خيارات',
              enabled: !_busy,
              onSelected: (v) {
                switch (v) {
                  case 'up':
                    _move(i, -1);
                    break;
                  case 'down':
                    _move(i, 1);
                    break;
                  case 'rename':
                    _rename(p);
                    break;
                  case 'delete':
                    _delete(p);
                    break;
                }
              },
              itemBuilder: (_) => [
                if (i > 0) const PopupMenuItem(value: 'up', child: Text('تحريك لفوق')),
                if (i < _presets.length - 1) const PopupMenuItem(value: 'down', child: Text('تحريك لتحت')),
                const PopupMenuItem(value: 'rename', child: Text('تغيير الاسم')),
                const PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: AppColors.danger))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
