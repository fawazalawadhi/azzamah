import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// زر عزّامة الأساسي (CTA): تعبئة متدرّجة ذهبية مع لمعان متحرك خفيف
/// يمر عليها باستمرار — نفس تأثير `.btn-primary` بالموقع التسويقي.
///
/// استخدمه بدل أي `ElevatedButton` يدوي بلوان CTA مباشرة، عشان أي تعديل
/// مستقبلي على شكل الزر الأساسي (تدرج/سرعة اللمعان/الارتفاع) يصير بمكان
/// واحد فقط وينعكس بكل الشاشات.
///
/// مثال:
/// ```dart
/// ShimmerGoldButton(
///   label: 'صمّم دعوتك مجاناً',
///   icon: Icons.auto_awesome,
///   onPressed: () => Navigator.pushNamed(context, '/design'),
/// )
/// ```
class ShimmerGoldButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final double borderRadius;
  final bool expand; // true = ياخذ كامل عرض الأب (زر رئيسي بشاشة)
  final bool loading;

  const ShimmerGoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 54,
    this.borderRadius = 14,
    this.expand = false,
    this.loading = false,
  });

  @override
  State<ShimmerGoldButton> createState() => _ShimmerGoldButtonState();
}

class _ShimmerGoldButtonState extends State<ShimmerGoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null || widget.loading;

    final child = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // شريط لمعان يتحرك من اليمين لليسار باستمرار فوق التدرج الذهبي الثابت
        final t = _controller.value; // 0..1
        return Container(
          height: widget.height,
          width: widget.expand ? double.infinity : null,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: disabled
                ? LinearGradient(colors: [Colors.grey.shade400, Colors.grey.shade500])
                : LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: const [AppColors.goldDeep, AppColors.gold, AppColors.goldDeep],
                    stops: [
                      (t - 0.35).clamp(0.0, 1.0),
                      t.clamp(0.0, 1.0),
                      (t + 0.35).clamp(0.0, 1.0),
                    ],
                  ),
            boxShadow: disabled
                ? null
                : [
                    BoxShadow(
                      color: AppColors.goldDeep.withOpacity(.35),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
          ),
          alignment: Alignment.center,
          child: widget.loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, color: Colors.white, size: 19),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                      ),
                    ),
                  ],
                ),
        );
      },
    );

    final button = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        onTap: disabled ? null : widget.onPressed,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: child),
      ),
    );

    if (widget.expand) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}
