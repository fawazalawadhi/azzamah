/// أسماء القوالب ما تتكرر. القاعدة هنا لازم تطابق azz_template_name_key
/// في security-fix/phase29_unique_template_names.sql.

const kTemplateNameTakenMessage = 'اسم القالب محجوز: فيه قالب ثاني بنفس الاسم. اختر اسم غيره.';

/// علامة يرجّعها السيرفر (details) لما يرفض اسم مكرر.
const kTemplateNameTakenCode = 'azz_template_name_taken';

class TemplateNameTaken implements Exception {
  const TemplateNameTaken();

  @override
  String toString() => kTemplateNameTakenMessage;
}

bool isTemplateNameTakenError(Object e) =>
    e is TemplateNameTaken || e.toString().contains(kTemplateNameTakenCode);

/// صيغة المقارنة: ما تفرق المسافات الزائدة ولا حالة الحروف ولا التشكيل
/// والتطويل، وأ/إ/آ مثل ا، وة مثل ه، وى مثل ي (نفس بحث القوالب).
String templateNameKey(String name) => name
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u065F\u0670\u0640\u061C\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
