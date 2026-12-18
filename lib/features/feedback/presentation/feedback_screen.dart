import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  static const List<String> _categories = <String>[
    'Feature Idea',
    'Bug Report',
    'UI / Design',
    'General',
  ];

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  String _selectedCategory = _categories.first;
  bool _isSending = false;
  bool _sentSuccess = false;
  bool _initializedEmail = false;

  @override
  void dispose() {
    _emailController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit({
    required String studentName,
    required String studentId,
  }) async {
    if (_isSending) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSending = true);
    try {
      await ref.read(feedbackServiceProvider).submitFeedback(
            senderName: studentName,
            senderStudentId: studentId,
            senderEmail: _emailController.text.trim(),
            category: _selectedCategory,
            subject: _subjectController.text.trim(),
            message: _messageController.text.trim(),
          );
      if (!mounted) return;
      setState(() => _sentSuccess = true);
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString())),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final profileEmail = profile?.email ?? '';
    final hasValidStudentEmail = profileEmail.contains('@');

    if (!_initializedEmail && hasValidStudentEmail) {
      _initializedEmail = true;
      _emailController.text = profileEmail;
    }

    final semantic = context.semantic;

    return Scaffold(
      appBar: AppBar(title: const Text('Send Feedback')),
      body: SafeArea(
        child: _sentSuccess
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: semantic.successContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 36,
                            color: semantic.success,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Feedback Sent',
                          style: context.textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Thank you for helping improve the AUST IUMS app.',
                          textAlign: TextAlign.center,
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: context.textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : AdaptiveContent(
                maxWidth: 720,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.xxl,
                  ),
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Topic',
                            style: context.textTheme.labelMedium,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final cat in _categories)
                                ChoiceChip(
                                  label: Text(cat),
                                  selected: _selectedCategory == cat,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = cat),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _emailController,
                            readOnly: hasValidStudentEmail,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: hasValidStudentEmail
                                  ? 'Student Email'
                                  : 'Student Email (Optional)',
                              hintText: 'your.id@aust.edu',
                              prefixIcon: const Icon(Icons.badge_outlined),
                              suffixIcon: hasValidStudentEmail
                                  ? Icon(
                                      Icons.verified_outlined,
                                      size: 18,
                                      color: semantic.success,
                                    )
                                  : null,
                            ),
                            validator: (val) {
                              final text = (val ?? '').trim();
                              if (text.isNotEmpty && !text.contains('@')) {
                                return 'Enter a valid email or leave blank.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            controller: _subjectController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Subject',
                              hintText: 'Short summary of your feedback',
                              prefixIcon: Icon(Icons.title_rounded),
                            ),
                            validator: (val) {
                              if ((val ?? '').trim().length < 3) {
                                return 'Please enter a short subject.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            controller: _messageController,
                            maxLines: 5,
                            minLines: 4,
                            textInputAction: TextInputAction.newline,
                            decoration: const InputDecoration(
                              labelText: 'Feedback Message',
                              hintText:
                                  'Tell us what worked well or what we should improve...',
                              alignLabelWithHint: true,
                            ),
                            validator: (val) {
                              if ((val ?? '').trim().length < 8) {
                                return 'Please write a few words of feedback.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton.icon(
                            onPressed: _isSending
                                ? null
                                : () => _submit(
                                      studentName:
                                          profile?.name ?? 'AUST Student',
                                      studentId: profile?.id ?? 'N/A',
                                    ),
                            icon: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded),
                            label: Text(
                              _isSending ? 'Sending...' : 'Send Feedback',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                ),
              ),
      ),
    );
  }
}
