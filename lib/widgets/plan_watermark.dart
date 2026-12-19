import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/plan_limits.dart';

/// العلامة الإجبارية لكل الباقات بلا استثناء (مجانية أو مدفوعة). العلامة
/// شارة صغيرة واحدة أسفل الدعوة بنص "صنع بواسطة عزّامة" (نفس تصميم
/// `_AzzamahFooter` القديم بـ`live_preview.dart`) - **مو** نمط متكرر
/// يغطي الشاشة كاملة كما كان مطبّقاً سابقاً بالخطأ. تُستخدم بمكانين:
/// `LivePreview` (المعاينة الحية + رابط الدعوة اللي يفتحه الضيف) و
/// `PrintableInvitation` (تصدير PDF) - كل استدعاء يحدد موضعها بنفسه
/// (عادة `Positioned` أسفل المحتوى، مو `Positioned.fill`).
///
/// **لا توجد أي باقة تزيل هذه العلامة.** حقل `PlanLimits.allowWatermarkRemoval`
/// أُبقي بالموديل فقط لتوافق شكل الصف القادم من قاعدة البيانات
/// (public.plan_limits) ولا يُقرأ هنا إطلاقاً - العلامة تُبنى دائماً
/// بغض النظر عن قيمته أو عن الباقة.
///
/// الاستثناء الوحيد: الأدمن يقدر يشيلها من دعوة معيّنة (تخصيص الدعوة،
/// phase22) وهذا يوصل هنا كـ `limits.hideWatermark`.
Widget buildPlanWatermark(PlanLimits limits) {
  if (limits.hideWatermark) return const SizedBox.shrink();
  return const _AzzamahMarkBadge();
}

/// رابط العلامة داخل الدعوات (بتتبّع المصدر).
const kMadeByAzzamahUrl = 'https://azzamah.com/?utm_source=invite&utm_medium=footer';

class _AzzamahMarkBadge extends StatelessWidget {
  const _AzzamahMarkBadge();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.45),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withOpacity(0.5), width: 1),
            ),
            child: GestureDetector(
              onTap: () async {
                await launchUrl(Uri.parse(kMadeByAzzamahUrl), mode: LaunchMode.externalApplication);
              },
              child: Text(
                'صنع بواسطة عزّامة',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.black.withOpacity(0.6),
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
