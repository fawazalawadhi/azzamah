import 'package:flutter/material.dart';
import '../../../models/invitation_draft.dart';
import '../../../providers/design_provider.dart';

/// محرر "قواعد وتعليمات الحفل": كل شرط عنصر مستقل بقائمة (يضاف/يُحذف
/// لحاله)، بدل مربع نص واحد متصل. يدير متحكم إدخال الشرط الجديد داخلياً
/// عشان لا نحتاج نضيف متحكم جديد بكل شاشة التصميم الأب.
class RulesEditor extends StatefulWidget {
  final DesignProvider design;
  final InvitationDraft draft;
  const RulesEditor({super.key, required this.design, required this.draft});

  @override
  State<RulesEditor> createState() => _RulesEditorState();
}

class _RulesEditorState extends State<RulesEditor> {
  final _newRuleController = TextEditingController();

  @override
  void dispose() {
    _newRuleController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _newRuleController.text.trim();
    if (text.isEmpty) return;
    widget.design.addRule(text);
    _newRuleController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final rules = widget.draft.rulesList;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('قواعد وتعليمات الحفل (اختياري)', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('كل شرط يضاف يظهر ببار مستقل بالدعوة', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        const SizedBox(height: 10),
        for (int i = 0; i < rules.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(rules[i]),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف الشرط',
                  icon: const Icon(Icons.close, size: 18, color: Colors.redAccent),
                  onPressed: () => widget.design.removeRule(i),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newRuleController,
                decoration: const InputDecoration(hintText: 'اكتب شرط جديد واضغط إضافة...'),
                onSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'إضافة الشرط',
              onPressed: _submit,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ],
    );
  }
}
