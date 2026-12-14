/// عنصر واحد ببرنامج الحفل (Timeline): وقت + وصف. لكل عنصر معرّف ثابت
/// [id] يبقى نفسه طول عمر العنصر (يُنشأ لحظة الإضافة) - يُستخدم للتعديل
/// والحذف الدقيق بدل الاعتماد على رقم الموضع بالقائمة (اللي ممكن يتغيّر).
class ProgramItem {
  final String id;
  String time; // مثال: "07:00" أو "المساء" - نص حر بدون قيود صيغة
  String label; // مثال: "استقبال الضيوف"

  ProgramItem({required this.id, this.time = '', this.label = ''});

  Map<String, dynamic> toJson() => {'id': id, 'time': time, 'label': label};

  factory ProgramItem.fromJson(Map<String, dynamic> json) => ProgramItem(
        id: json['id'] as String,
        time: json['time'] as String? ?? '',
        label: json['label'] as String? ?? '',
      );
}
