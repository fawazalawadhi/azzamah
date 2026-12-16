import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// قطع واجهة مشتركة للهوية الموحّدة (توتي وذهبي): الشعار، أزرار الأيقونات
/// المدوّرة، التبويبات على شكل حبوب، وبطاقات الأقسام القابلة للطي.
/// الهدف إن كل الشاشات تستخدم نفس القطع بدل ما كل شاشة ترسم بطريقتها.

/// الشعار: أيقونة التطبيق + كلمة "عزّامة" بخط الرقعة.
class BrandTitle extends StatelessWidget {
  final double iconSize;
  final double fontSize;
  final Color color;
  const BrandTitle({super.key, this.iconSize = 34, this.fontSize = 26, this.color = AppColors.mulberry});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(iconSize * 0.24),
          child: Image.asset('assets/images/app_icon.png', width: iconSize, height: iconSize, fit: BoxFit.cover),
        ),
        const SizedBox(width: 8),
        Text(
          'عزّامة',
          style: TextStyle(fontFamily: 'Aref Ruqaa Swashes', fontWeight: FontWeight.w700, fontSize: fontSize, height: 1.1, color: color),
        ),
      ],
    );
  }
}

/// زر أيقونة أبيض مدوّر الزوايا (القائمة، الرجوع...) بمساحة لمس 44.
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color background;
  final Color foreground;
  const RoundIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.background = Colors.white,
    this.foreground = AppColors.mulberryDeep,
  });

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      elevation: 0,
      shadowColor: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: background == Colors.white ? [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .08), blurRadius: 10, offset: const Offset(0, 2))] : null,
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 22, color: foreground),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// زر حبة (Pill) صغير بلون توتي فاتح، مثل "دعواتي" بالرأس.
class TintPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  const TintPillButton({super.key, required this.icon, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.mulberry,
        backgroundColor: AppColors.mulberryTint,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
    );
  }
}

/// تبويبات على شكل حبوب داخل شريط أبيض، مربوطة بـ TabController.
class PillTabBar extends StatelessWidget implements PreferredSizeWidget {
  final TabController controller;
  final List<String> labels;
  final List<IconData>? icons;
  final bool scrollable;
  final EdgeInsetsGeometry margin;
  const PillTabBar({
    super.key,
    required this.controller,
    required this.labels,
    this.icons,
    this.scrollable = false,
    this.margin = const EdgeInsets.fromLTRB(14, 4, 14, 8),
  });

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .06), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: TabBar(
        controller: controller,
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(999)),
        labelColor: Colors.white,
        unselectedLabelColor: AppColors.textMuted,
        labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700, fontSize: 14),
        unselectedLabelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w600, fontSize: 14),
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        splashBorderRadius: BorderRadius.circular(999),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        tabs: [
          for (var i = 0; i < labels.length; i++)
            Tab(
              height: 40,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icons != null && i < icons!.length) ...[Icon(icons![i], size: 17), const SizedBox(width: 6)],
                  Text(labels[i]),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// بطاقة قسم بيضاء قابلة للطي: أيقونة بمربع توتي فاتح + عنوان + وصف قصير.
class SettingsCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool initiallyExpanded;
  const SettingsCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.children,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    // الظل على Container، واللون الأبيض على Material داخله (عشان تأثير
    // الضغط بـ ExpansionTile يظهر صح).
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .06), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            // مسافة فوق أول عنصر: ExpansionTile يقص محتواه عند حدّه العلوي،
            // وعنوان الحقل العائم (labelText) يطلع فوق إطار الحقل بحوالي 10px،
            // فبدون هالمسافة كان عنوان أول حقل بالبطاقة ينقص من فوق.
            childrenPadding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            iconColor: AppColors.mulberry,
            collapsedIconColor: AppColors.textMuted,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(13)),
              alignment: Alignment.center,
              child: Icon(icon, size: 20, color: AppColors.mulberry),
            ),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.mulberryDeep)),
            subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.4)),
            children: children,
          ),
        ),
      ),
    );
  }
}

/// عنوان فرعي صغير داخل بطاقة الإعدادات.
class CardLabel extends StatelessWidget {
  final String text;
  final String? hint;
  const CardLabel(this.text, {super.key, this.hint});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.mulberryDeep)),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!, style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.4)),
          ],
        ],
      ),
    );
  }
}
