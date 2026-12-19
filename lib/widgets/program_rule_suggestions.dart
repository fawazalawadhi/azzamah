import 'package:flutter/material.dart';

import '../models/program_rule_icons.dart';
import '../theme/app_theme.dart';

/// أيقونة Flutter لنوع عنصر البرنامج، بنفس شكل أيقونة صفحة الضيف تقريباً.
IconData programKindIcon(ProgramIconKind? kind) {
  switch (kind) {
    case ProgramIconKind.reception:
      return Icons.celebration_outlined;
    case ProgramIconKind.zaffa:
      return Icons.favorite_border;
    case ProgramIconKind.dinner:
      return Icons.restaurant;
    case ProgramIconKind.cake:
      return Icons.cake_outlined;
    case ProgramIconKind.gifts:
      return Icons.card_giftcard;
    case ProgramIconKind.coffee:
      return Icons.local_cafe_outlined;
    case ProgramIconKind.speech:
      return Icons.mic_none;
    case ProgramIconKind.shabka:
      return Icons.diamond_outlined;
    case ProgramIconKind.farewell:
      return Icons.door_front_door_outlined;
    case ProgramIconKind.prayer:
      return Icons.nightlight_outlined;
    case ProgramIconKind.poetry:
      return Icons.history_edu;
    case ProgramIconKind.music:
      return Icons.music_note_outlined;
    case null:
      return Icons.auto_awesome_outlined;
  }
}

IconData ruleKindIcon(RuleIconKind kind) {
  switch (kind) {
    case RuleIconKind.smoking:
      return Icons.smoking_rooms_outlined;
    case RuleIconKind.photo:
      return Icons.photo_camera_outlined;
    case RuleIconKind.phone:
      return Icons.smartphone;
    case RuleIconKind.children:
      return Icons.child_care;
    case RuleIconKind.dress:
      return Icons.checkroom;
    case RuleIconKind.time:
      return Icons.schedule;
    case RuleIconKind.parking:
      return Icons.local_parking;
    case RuleIconKind.general:
      return Icons.check_circle_outline;
  }
}

/// أيقونة عنصر البرنامج داخل دائرة بلون الدعوة (نفس اللي يشوفه الضيف).
class ProgramItemIcon extends StatelessWidget {
  final String label;
  final double size;
  const ProgramItemIcon({super.key, required this.label, this.size = 34});

  @override
  Widget build(BuildContext context) {
    return _IconCircle(icon: programKindIcon(programIconKind(label)), size: size);
  }
}

/// أيقونة القاعدة داخل دائرة، ولقاعدة المنع شارة حمراء بالزاوية.
class RuleItemIcon extends StatelessWidget {
  final String rule;
  final double size;
  const RuleItemIcon({super.key, required this.rule, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final k = ruleIconKind(rule);
    return _IconCircle(icon: ruleKindIcon(k.kind), size: size, no: k.no);
  }
}

class _IconCircle extends StatelessWidget {
  final IconData icon;
  final double size;
  final bool no;
  const _IconCircle({required this.icon, required this.size, this.no = false});

  @override
  Widget build(BuildContext context) {
    final badge = size * 0.42;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: AppColors.mulberryTint, shape: BoxShape.circle),
            child: Icon(icon, size: size * 0.52, color: AppColors.mulberry),
          ),
          if (no)
            PositionedDirectional(
              top: -2,
              end: -2,
              child: Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(
                  color: const Color(0xFFC0392B),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Center(
                  child: Container(width: badge * 0.5, height: 2, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// اقتراحات جاهزة تحت حقل الإضافة. تتصفّى حسب اللي ينكتب، وكل اقتراح
/// بأيقونته اللي بتطلع للضيف.
class ItemSuggestions extends StatelessWidget {
  final List<String> suggestions;
  final bool rules;
  final ValueChanged<String> onPick;
  const ItemSuggestions({super.key, required this.suggestions, required this.rules, required this.onPick});

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in suggestions)
            ActionChip(
              avatar: Icon(
                rules ? ruleKindIcon(ruleIconKind(s).kind) : programKindIcon(programIconKind(s)),
                size: 17,
                color: AppColors.mulberry,
              ),
              label: Text(s),
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink),
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppColors.line),
              onPressed: () => onPick(s),
            ),
        ],
      ),
    );
  }
}
