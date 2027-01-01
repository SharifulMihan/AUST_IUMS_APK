import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/club_models.dart';
import '../domain/coordinator_models.dart';
import 'club_widgets.dart';
import 'coordinator_providers.dart';

class _ClubCodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final clipped = cleaned.length > 6 ? cleaned.substring(0, 6) : cleaned;
    return TextEditingValue(
      text: clipped,
      selection: TextSelection.collapsed(offset: clipped.length),
    );
  }
}

/// Join as club coordinator (`29-join-coordinator`, `30-join-wrong`, `31-join-confirm`).
class JoinCoordinatorScreen extends ConsumerStatefulWidget {
  const JoinCoordinatorScreen({super.key});

  @override
  ConsumerState<JoinCoordinatorScreen> createState() =>
      _JoinCoordinatorScreenState();
}

class _JoinCoordinatorScreenState extends ConsumerState<JoinCoordinatorScreen> {
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _checking = false;
  bool _joining = false;
  ClubCodeException? _error;

  @override
  void dispose() {
    _codeController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String get _code => _codeController.text.trim().toUpperCase();

  void _clear() {
    _codeController.clear();
    setState(() => _error = null);
    _focusNode.requestFocus();
  }

  Future<void> _onContinue() async {
    if (_checking || _code.length != 6) return;
    if (ref.read(appSessionProvider).isDemo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sign in with your IUMS account to join as a club coordinator.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });

    try {
      final club = await ref.read(clubCoordinatorApiProvider).checkCode(_code);
      if (!mounted) return;
      final confirmed = await _showConfirmJoinSheet(club);
      if (confirmed != true || !mounted) return;

      setState(() => _joining = true);
      final identity = ref.read(appIdentityProvider);
      final deptLabel = identity == null
          ? null
          : (identity.departmentCode.isNotEmpty &&
                  identity.year > 0 &&
                  identity.academicSemester > 0
              ? '${identity.departmentCode} ${identity.year}.${identity.academicSemester}'
              : identity.department);
      await ref.read(clubCoordinatorApiProvider).joinClub(
            _code,
            displayName: identity?.name,
            studentId: identity?.studentId,
            department: deptLabel,
          );
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      context.pushReplacement('/clubs/coordinator');
    } on ClubCodeException catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } on ClubApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _checking = false;
          _joining = false;
        });
      }
    }
  }

  Future<bool?> _showConfirmJoinSheet(ClubInfo club) {
    return showAmraustSheetOrDialog<bool>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ClubBrandIconTile(club: club, size: 68),
            ),
            const SizedBox(height: 16),
            Text(
              'Coordinate ${club.name}?',
              style: AmraustText.style(
                size: 26,
                weight: FontWeight.w800,
                width: 88,
                height: 1.15,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              club.fullName,
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                AmraustIcon('announcement', size: 20, color: semantic.action),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'You can post its announcements and posters',
                    style: AmraustText.body(color: semantic.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                AmraustIcon('users', size: 20, color: semantic.action),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Students see the club’s name, not yours. Admins see you as a coordinator.',
                    style: AmraustText.body(color: semantic.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            AmraustButton(
              label: 'Join as coordinator',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Not my club',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        );
      },
    );
  }

  String _statusMessage() {
    final err = _error;
    if (err == null) return '6 letters and numbers';
    if (err.kind == ClubCodeErrorKind.rateLimited || err.triesLeft == 0) {
      if (err.resetAt != null) {
        final timeStr = DateFormat('h:mm a').format(err.resetAt!.toLocal());
        return 'No tries left. Try again at $timeStr.';
      }
      return 'No tries left. Try again later.';
    }
    if (err.kind == ClubCodeErrorKind.wrongCode && err.triesLeft != null) {
      final n = err.triesLeft!;
      return 'This code did not work. $n ${n == 1 ? 'try' : 'tries'} left.';
    }
    return err.message;
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final hasError = _error != null;
    final canSubmit = _code.length == 6 && !_checking && !_joining &&
        _error?.kind != ClubCodeErrorKind.rateLimited &&
        _error?.triesLeft != 0;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        AmraustSpacing.pageSide,
        10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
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
              'Join as coordinator',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    final entrySection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Enter your club’s code',
          style: AmraustText.style(
            size: 28,
            weight: FontWeight.w800,
            width: 88,
            height: 1.15,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your club gives this code to its coordinators. Do not share it.',
          style: AmraustText.body(color: semantic.inkMuted),
        ),
        const SizedBox(height: 22),
        // Six visual boxes layered over ONE real TextField so typing & paste work.
        Stack(
          alignment: Alignment.center,
          children: [
            IgnorePointer(
              child: Row(
                children: [
                  for (var i = 0; i < 6; i++) ...[
                    Expanded(
                      child: Container(
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: semantic.surface,
                          borderRadius:
                              BorderRadius.circular(AmraustRadii.field),
                          border: Border.all(
                            color: hasError
                                ? semantic.danger
                                : (i < _code.length
                                    ? semantic.ink
                                    : semantic.hairline),
                            width: hasError || i < _code.length ? 2 : 1.4,
                          ),
                        ),
                        child: Text(
                          i < _code.length ? _code[i] : '',
                          style: AmraustText.style(
                            size: 26,
                            weight: FontWeight.w800,
                            width: 88,
                            height: 1.0,
                            color: hasError ? semantic.danger : semantic.ink,
                          ),
                        ),
                      ),
                    ),
                    if (i < 5) const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            SizedBox(
              height: 60,
              child: Opacity(
                opacity: 0.01,
                child: TextField(
                  key: const Key('coordinator_code_field'),
                  controller: _codeController,
                  focusNode: _focusNode,
                  autofocus: false,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: <TextInputFormatter>[_ClubCodeFormatter()],
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _onContinue(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (hasError) ...[
              Icon(Icons.error_outline_rounded, size: 18, color: semantic.danger),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                _statusMessage(),
                style: AmraustText.style(
                  size: 14.5,
                  weight: hasError ? FontWeight.w600 : FontWeight.w400,
                  height: 1.3,
                  color: hasError ? semantic.danger : semantic.inkMuted,
                ),
              ),
            ),
            TextButton(
              onPressed: _code.isEmpty && !hasError ? null : _clear,
              style: TextButton.styleFrom(
                foregroundColor: semantic.action,
                minimumSize: const Size(0, AmraustSizes.touchMin),
              ),
              child: const Text('Clear'),
            ),
          ],
        ),
      ],
    );

    final benefitsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustSectionTitle(
          title: 'As a coordinator you can',
          topPadding: isLargeTablet ? 0 : 18,
          horizontalPadding: 0,
        ),
        const AmraustRow(
          padding: EdgeInsets.symmetric(vertical: 8),
          leading: AmraustIconTile(iconName: 'announcement'),
          title: 'Post announcements',
          subtitle: 'Followers get one notification',
        ),
        const AmraustRow(
          padding: EdgeInsets.symmetric(vertical: 8),
          leading: AmraustIconTile(iconName: 'picture'),
          title: 'Add event posters',
          subtitle: 'They slide into the banner on Home',
        ),
        const AmraustRow(
          padding: EdgeInsets.symmetric(vertical: 8),
          leading: AmraustIconTile(iconName: 'plus'),
          title: 'Run more than one club',
          subtitle: 'Add each club with its own code',
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AmraustSpacing.pageSide,
                  10,
                  AmraustSpacing.pageSide,
                  20,
                ),
                child: isLargeTablet
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: entrySection),
                          const SizedBox(width: 28),
                          Expanded(child: benefitsSection),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          entrySection,
                          benefitsSection,
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                10,
                AmraustSpacing.pageSide,
                24,
              ),
              child: Align(
                alignment:
                    isLargeTablet ? Alignment.centerLeft : Alignment.center,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isLargeTablet ? 360 : double.infinity,
                  ),
                  child: AmraustButton(
                    label: _checking || _joining ? 'Checking...' : 'Continue',
                    onPressed: canSubmit ? _onContinue : null,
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
