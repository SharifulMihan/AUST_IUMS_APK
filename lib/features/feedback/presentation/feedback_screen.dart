import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

/// Flat Amraust Send Feedback screen matching `46-feedback`.
class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  static const List<({String label, String wireValue})> _categories =
      <({String label, String wireValue})>[
    (label: 'Feature idea', wireValue: 'Feature Idea'),
    (label: 'Bug', wireValue: 'Bug Report'),
    (label: 'Design', wireValue: 'UI / Design'),
    (label: 'Something else', wireValue: 'General'),
  ];

  final _nameController = TextEditingController();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  String _selectedWireValue = _categories.first.wireValue;
  String? _nameError;
  String? _subjectError;
  String? _messageError;
  bool _isSending = false;
  bool _sentSuccess = false;
  bool _initializedName = false;

  @override
  void dispose() {
    _nameController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSending) return;
    final name = _nameController.text.trim();
    final subject = _subjectController.text.trim();
    final message = _messageController.text.trim();

    setState(() {
      _nameError = name.length < 2 ? 'Please enter your name.' : null;
      _subjectError =
          subject.length < 3 ? 'Please enter a short subject.' : null;
      _messageError =
          message.length < 8 ? 'Please write a few words of feedback.' : null;
    });
    if (_nameError != null || _subjectError != null || _messageError != null) {
      return;
    }

    setState(() => _isSending = true);
    try {
      await ref.read(feedbackServiceProvider).submitFeedback(
            senderName: name,
            category: _selectedWireValue,
            subject: subject,
            message: message,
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
    final profileName = (profile?.name ?? '').trim();

    if (!_initializedName &&
        !ref.read(appSessionProvider).isDemo &&
        profileName.isNotEmpty &&
        profileName != 'AUST Student') {
      _initializedName = true;
      _nameController.text = profileName;
    }

    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        16,
        isLargeTablet ? 14 : 10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/more');
                  }
                },
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Send feedback',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: _sentSuccess
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(28),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  color: semantic.tint,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: AmraustIcon(
                                  'check',
                                  size: 36,
                                  color: semantic.action,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                'Feedback sent',
                                style: AmraustText.tabTitle(
                                  isTablet: isLargeTablet,
                                  color: semantic.ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Thank you for helping improve amraust.',
                                textAlign: TextAlign.center,
                                style: AmraustText.body(
                                  color: semantic.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 24),
                              AmraustButton(
                                label: 'Done',
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        8,
                        AmraustSpacing.pageSide,
                        32,
                      ),
                      child: AdaptiveContent(
                        maxWidth: 620,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'What is it about?',
                              style: AmraustText.style(
                                size: 15,
                                weight: FontWeight.w600,
                                height: 1.3,
                                color: semantic.ink,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final cat in _categories)
                                  AmraustChip(
                                    label: cat.label,
                                    selected:
                                        _selectedWireValue == cat.wireValue,
                                    onTap: () => setState(
                                      () => _selectedWireValue = cat.wireValue,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            AmraustTextField(
                              label: 'Subject',
                              controller: _subjectController,
                              hintText: 'A short summary',
                              errorText: _subjectError,
                              textInputAction: TextInputAction.next,
                              onChanged: (_) {
                                if (_subjectError != null) {
                                  setState(() => _subjectError = null);
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                            AmraustTextField(
                              label: 'Message',
                              controller: _messageController,
                              hintText: 'What worked well, or what should change?',
                              errorText: _messageError,
                              minLines: 4,
                              maxLines: 6,
                              textInputAction: TextInputAction.newline,
                              onChanged: (_) {
                                if (_messageError != null) {
                                  setState(() => _messageError = null);
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                            AmraustTextField(
                              label: 'Your name',
                              controller: _nameController,
                              hintText: 'Your display name',
                              errorText: _nameError,
                              textInputAction: TextInputAction.done,
                              onChanged: (_) {
                                if (_nameError != null) {
                                  setState(() => _nameError = null);
                                }
                              },
                            ),
                            const SizedBox(height: 26),
                            AmraustButton(
                              label: _isSending ? 'Sending...' : 'Send feedback',
                              loading: _isSending,
                              onPressed: _isSending ? null : _submit,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
