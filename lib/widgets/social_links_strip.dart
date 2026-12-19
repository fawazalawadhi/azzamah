import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/social_link.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';

/// "تابعنا": روابط السوشيل ميديا اللي يضيفها الأدمن (phase22). تنقرا من
/// دالة public_social_links العامة، والقسم كامل ما يطلع لو ما فيه روابط
/// (أو لو الملف لسه ما انشغّل).
class SocialLinksStrip extends StatefulWidget {
  const SocialLinksStrip({super.key});

  @override
  State<SocialLinksStrip> createState() => _SocialLinksStripState();
}

class _SocialLinksStripState extends State<SocialLinksStrip> {
  List<SocialLink> _links = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.rpc('public_social_links') as List;
      final links = rows
          .map((r) => SocialLink.fromJson(Map<String, dynamic>.from(r as Map)))
          .where((l) => isValidSocialUrl(l.url))
          .toList();
      if (mounted) setState(() => _links = links);
    } catch (_) {
      // ما فيه روابط أو ما انشغّل الملف: القسم يبقى مخفي
    }
  }

  Future<void> _open(SocialLink l) async {
    try {
      await launchUrl(Uri.parse(l.url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح الرابط')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Text('تابعنا', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSoft)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final l in _links)
                ActionChip(
                  avatar: const Icon(Icons.open_in_new_rounded, size: 16, color: AppColors.mulberry),
                  label: Text(l.displayName),
                  labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mulberry),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.line),
                  onPressed: () => _open(l),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
