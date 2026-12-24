import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/admin_models.dart';
import '../providers/admin_providers.dart';
import '../theme/admin_theme.dart';

class QuizEditorSheet extends ConsumerStatefulWidget {
  const QuizEditorSheet({
    super.key,
    this.existingQuiz,
    this.initialSectionKey,
  });

  final AdminQuizDoc? existingQuiz;
  final String? initialSectionKey;

  @override
  ConsumerState<QuizEditorSheet> createState() => _QuizEditorSheetState();
}

class _QuizEditorSheetState extends ConsumerState<QuizEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _subjectController;
  late final TextEditingController _topicController;
  late final TextEditingController _customSectionController;
  late final TextEditingController _termController;

  bool _useCustomSection = false;
  String _term = 'spring2026';
  String _dept = 'cse';
  String _yearSem = '3-2';
  String _section = 'a';

  late DateTime _selectedDateTime;
  bool _sendPush = true;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.existingQuiz != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingQuiz;
    _subjectController = TextEditingController(text: existing?.subjectName ?? '');
    _topicController = TextEditingController(text: existing?.topic ?? '');

    final seedKey = existing?.sectionKey ?? widget.initialSectionKey ?? '';
    _customSectionController = TextEditingController(text: seedKey);

    if (seedKey.isNotEmpty) {
      final parts = seedKey.split('_');
      if (parts.length == 4 &&
          SectionKeyHelper.departments.contains(parts[1]) &&
          SectionKeyHelper.yearSemesters.contains(parts[2]) &&
          SectionKeyHelper.sections.contains(parts[3])) {
        _term = parts[0];
        _dept = parts[1];
        _yearSem = parts[2];
        _section = parts[3];
      } else {
        _useCustomSection = true;
      }
    }
    _termController = TextEditingController(text: _term);

    if (existing != null) {
      _selectedDateTime = existing.dateTime.toLocal();
    } else {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      _selectedDateTime = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10);
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _topicController.dispose();
    _customSectionController.dispose();
    _termController.dispose();
    super.dispose();
  }

  String get _resolvedSectionKey {
    if (_isEditing) return widget.existingQuiz!.sectionKey;
    if (_useCustomSection) {
      return _customSectionController.text.trim().toLowerCase();
    }
    return SectionKeyHelper.build(
      term: _term,
      dept: _dept,
      yearSem: _yearSem,
      section: _section,
    );
  }

  void _applyKnownSection(String key) {
    final parts = key.split('_');
    setState(() {
      if (parts.length == 4 &&
          SectionKeyHelper.departments.contains(parts[1]) &&
          SectionKeyHelper.yearSemesters.contains(parts[2]) &&
          SectionKeyHelper.sections.contains(parts[3])) {
        _useCustomSection = false;
        _term = parts[0];
        _termController.text = _term;
        _dept = parts[1];
        _yearSem = parts[2];
        _section = parts[3];
      } else {
        _useCustomSection = true;
        _customSectionController.text = key;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _selectedDateTime.isBefore(now) ? now : _selectedDateTime;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _isEditing ? DateTime(2024) : now,
      lastDate: now.add(const Duration(days: 364)),
    );
    if (picked == null) return;
    setState(() {
      _selectedDateTime = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _selectedDateTime.hour,
        _selectedDateTime.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (picked == null) return;
    setState(() {
      _selectedDateTime = DateTime(
        _selectedDateTime.year,
        _selectedDateTime.month,
        _selectedDateTime.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final sectionKey = _resolvedSectionKey;
    if (!SectionKeyHelper.isValid(sectionKey)) {
      setState(() => _error = 'Section key must match [a-z0-9_-]{5,40}.');
      return;
    }
    if (!_isEditing && !_selectedDateTime.isAfter(DateTime.now())) {
      setState(() => _error = 'Quiz date & time must be in the future.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final repo = ref.read(adminFirestoreRepositoryProvider);
    try {
      if (_isEditing) {
        final existing = widget.existingQuiz!;
        await repo.updateQuiz(
          sectionKey: existing.sectionKey,
          quizId: existing.id,
          subjectName: _subjectController.text,
          topic: _topicController.text,
          dateTime: _selectedDateTime,
        );
        if (mounted) Navigator.of(context).pop('Updated "${_subjectController.text.trim()}".');
      } else {
        final result = await repo.createQuiz(
          sectionKey: sectionKey,
          subjectName: _subjectController.text,
          topic: _topicController.text,
          dateTime: _selectedDateTime,
          sendPush: _sendPush,
        );
        final msg = result.pushStatus == null
            ? 'Quiz added to ${SectionKeyHelper.formatDisplay(sectionKey).label}.'
            : 'Quiz added. ${result.pushStatus}';
        if (mounted) Navigator.of(context).pop(msg);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final knownSections = ref.watch(knownSectionsProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final currentKey = _resolvedSectionKey;
    final isKeyValid = SectionKeyHelper.isValid(currentKey);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.semantic.cardBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _isEditing ? 'Edit Quiz' : 'Add Shared Quiz',
                style: context.textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              if (_isEditing)
                InputDecorator(
                  decoration: const InputDecoration(labelText: 'Section'),
                  child: Text(
                    '${SectionKeyHelper.formatDisplay(widget.existingQuiz!.sectionKey).label} (${widget.existingQuiz!.sectionKey})',
                    style: context.textTheme.bodyMedium,
                  ),
                )
              else ...[
                if (knownSections.isNotEmpty) ...[
                  Text('Active Sections', style: context.textTheme.labelMedium),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final key in knownSections.take(12))
                        ChoiceChip(
                          label: Text(SectionKeyHelper.formatDisplay(key).label),
                          selected: currentKey == key,
                          onSelected: (_) => _applyKnownSection(key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Text('Section Picker', style: context.textTheme.labelMedium),
                    const Spacer(),
                    TextButton(
                      onPressed: () =>
                          setState(() => _useCustomSection = !_useCustomSection),
                      child: Text(
                        _useCustomSection ? 'Use dropdowns' : 'Custom key',
                      ),
                    ),
                  ],
                ),
                if (_useCustomSection)
                  TextFormField(
                    controller: _customSectionController,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Raw section key',
                      hintText: 'spring2026_cse_3-2_a',
                    ),
                    onChanged: (_) => setState(() {}),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _termController,
                          decoration: const InputDecoration(labelText: 'Term ID'),
                          onChanged: (v) => setState(() => _term = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('dept_$_dept'),
                          initialValue: _dept,
                          decoration: const InputDecoration(labelText: 'Dept'),
                          items: [
                            for (final d in SectionKeyHelper.departments)
                              DropdownMenuItem(
                                value: d,
                                child: Text(d.toUpperCase()),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _dept = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('ys_$_yearSem'),
                          initialValue: _yearSem,
                          decoration: const InputDecoration(labelText: 'Year-Sem'),
                          items: [
                            for (final ys in SectionKeyHelper.yearSemesters)
                              DropdownMenuItem(value: ys, child: Text(ys)),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _yearSem = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('sec_$_section'),
                          initialValue: _section,
                          decoration: const InputDecoration(labelText: 'Section'),
                          items: [
                            for (final s in SectionKeyHelper.sections)
                              DropdownMenuItem(
                                value: s,
                                child: Text(s.toUpperCase()),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _section = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  isKeyValid ? 'Key: $currentKey' : 'Invalid key: $currentKey',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: isKeyValid
                        ? context.semantic.success
                        : context.semantic.danger,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _subjectController,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Subject name',
                  hintText: 'e.g. CSE 3201',
                ),
                validator: (v) {
                  final text = (v ?? '').trim();
                  if (text.isEmpty) return 'Subject name is required';
                  if (text.length > 60) return 'Max 60 characters';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _topicController,
                maxLength: 120,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Topic / syllabus (optional)',
                  hintText: 'e.g. Chapter 3 & Normalization',
                ),
                validator: (v) =>
                    (v ?? '').trim().length > 120 ? 'Max 120 characters' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(DateFormat('d MMM yyyy').format(_selectedDateTime)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text(DateFormat('h:mm a').format(_selectedDateTime)),
                    ),
                  ),
                ],
              ),
              if (!_isEditing) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Notify section via push'),
                  subtitle: const Text('Sends an FCM alert to subscribed students'),
                  value: _sendPush,
                  onChanged: (v) => setState(() => _sendPush = v),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: context.semantic.danger, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_isEditing ? 'Save Changes' : 'Create Quiz'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
