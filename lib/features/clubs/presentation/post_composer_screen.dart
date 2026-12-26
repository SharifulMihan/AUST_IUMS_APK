import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../data/poster_image_processor.dart';
import '../domain/club_models.dart';
import '../domain/coordinator_models.dart';
import 'club_widgets.dart';
import 'clubs_providers.dart';
import 'coordinator_providers.dart';

/// Create or edit a club poster or announcement (`34-new-post`, `35-new-announcement`,
/// `36-post-confirm`, `37-announce-confirm`).
class PostComposerScreen extends ConsumerStatefulWidget {
  const PostComposerScreen({
    super.key,
    this.editingPost,
  });

  final ClubPost? editingPost;

  @override
  ConsumerState<PostComposerScreen> createState() => _PostComposerScreenState();
}

class _PostComposerScreenState extends ConsumerState<PostComposerScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _placeController = TextEditingController();
  final TextEditingController _detailsController = TextEditingController();

  late final String _requestId;
  String? _selectedClubId;
  ClubPostKind _kind = ClubPostKind.poster;
  DateTime? _eventDate;
  TimeOfDay? _eventTime;
  bool _notify = true;

  Uint8List? _croppedPosterBytes;
  Uint8List? _pendingUploadBytes;
  int? _originalPosterBytes;
  int? _compressedPosterBytes;
  String? _uploadedPosterId;
  String? _existingPosterUrl;
  bool _removeExistingPoster = false;
  bool _uploading = false;
  double _uploadProgress = 0.0;
  bool _submitting = false;
  String? _errorText;

  bool get _isEditing => widget.editingPost != null;

  bool get _hasAttachedPoster =>
      _croppedPosterBytes != null ||
      (_existingPosterUrl != null &&
          _existingPosterUrl!.trim().isNotEmpty &&
          !_removeExistingPoster);

  String? _compressionCaption() {
    final comp = _compressedPosterBytes;
    if (comp == null) return null;
    final kb = comp < 1024 ? '$comp B' : '${(comp / 1024).round()} KB';
    final orig = _originalPosterBytes ?? 0;
    if (orig > comp && orig > 0) {
      final saved = (((orig - comp) / orig) * 100).round().clamp(0, 99);
      return 'Compressed to $kb (saved $saved%)';
    }
    return 'Compressed to $kb';
  }

  @override
  void initState() {
    super.initState();
    _requestId = const Uuid().v4().replaceAll('-', '');
    final existing = widget.editingPost;
    if (existing != null) {
      _selectedClubId = existing.clubId;
      _kind = existing.kind;
      _titleController.text = existing.title;
      _placeController.text = existing.place;
      _detailsController.text = existing.details;
      _existingPosterUrl = existing.posterUrl;
      if (existing.eventAt != null) {
        final local = existing.eventAt!.toLocal();
        _eventDate = DateTime(local.year, local.month, local.day);
        if (existing.hasTime) {
          _eventTime = TimeOfDay(hour: local.hour, minute: local.minute);
        }
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _placeController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  DateTime? _combinedEventAt() {
    if (_eventDate == null) return null;
    if (_eventTime == null) {
      return DateTime(_eventDate!.year, _eventDate!.month, _eventDate!.day);
    }
    return DateTime(
      _eventDate!.year,
      _eventDate!.month,
      _eventDate!.day,
      _eventTime!.hour,
      _eventTime!.minute,
    );
  }

  Future<void> _pickAndCropPoster(String clubId) async {
    if (_uploading) return;
    setState(() => _errorText = null);

    final rawBytes = await ref.read(posterImagePickerProvider)();
    if (rawBytes == null || rawBytes.isEmpty || !mounted) return;

    final cropParams = await _showCropSheet(rawBytes);
    if (cropParams == null || !mounted) return;

    setState(() {
      _uploading = true;
      _uploadProgress = 0.08;
      _errorText = null;
    });

    try {
      final result = await PosterImageProcessor.processWithStatsInBackground(
        rawBytes,
        alignX: cropParams.alignX,
        alignY: cropParams.alignY,
        zoom: cropParams.zoom,
      );
      if (!mounted) return;
      setState(() {
        _croppedPosterBytes = result.bytes;
        _pendingUploadBytes = result.bytes;
        _originalPosterBytes = result.originalBytes;
        _compressedPosterBytes = result.compressedBytes;
        _uploadedPosterId = null;
        _removeExistingPoster = false;
        _uploadProgress = 0.2;
      });
      await _uploadProcessedBytes(clubId, result.bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.toString();
        _uploading = false;
      });
    }
  }

  Future<void> _uploadProcessedBytes(String clubId, Uint8List bytes) async {
    setState(() {
      _uploading = true;
      _uploadProgress = 0.2;
      _errorText = null;
    });
    try {
      final uploaded = await ref.read(clubCoordinatorApiProvider).uploadPoster(
            clubId: clubId,
            bytes: bytes,
            onProgress: (p) {
              if (!mounted) return;
              setState(() => _uploadProgress = (0.2 + p * 0.8).clamp(0.0, 1.0));
            },
          );
      if (!mounted) return;
      setState(() {
        _uploadedPosterId = uploaded.posterId;
        _uploadProgress = 1.0;
      });
    } on CoordinatorAccessRevokedException catch (e) {
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _errorText = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<({double alignX, double alignY, double zoom})?> _showCropSheet(
    Uint8List rawBytes,
  ) {
    var alignX = 0.0;
    var alignY = 0.0;
    var zoom = 1.0;

    return showAmraustSheetOrDialog<
        ({double alignX, double alignY, double zoom})>(
      context: context,
      title: 'Crop poster (2:1)',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final semantic = ctx.semantic;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 2 / 1,
                  child: ClipRect(
                    child: Transform.scale(
                      scale: zoom,
                      child: Image.memory(
                        rawBytes,
                        fit: BoxFit.cover,
                        alignment: Alignment(alignX, alignY),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Zoom',
                style: AmraustText.rowSubtitle(color: semantic.inkMuted),
              ),
              Slider(
                value: zoom,
                min: 1.0,
                max: 2.5,
                onChanged: (v) => setSheetState(() => zoom = v),
              ),
              Text(
                'Position',
                style: AmraustText.rowSubtitle(color: semantic.inkMuted),
              ),
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: alignX,
                      min: -1.0,
                      max: 1.0,
                      onChanged: (v) => setSheetState(() => alignX = v),
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: alignY,
                      min: -1.0,
                      max: 1.0,
                      onChanged: (v) => setSheetState(() => alignY = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AmraustButton(
                label: 'Use this crop',
                onPressed: () => Navigator.of(ctx).pop((
                  alignX: alignX,
                  alignY: alignY,
                  zoom: zoom,
                )),
              ),
              const SizedBox(height: 6),
              AmraustButton(
                label: 'Cancel',
                variant: AmraustButtonVariant.text,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _eventDate ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _eventDate = picked);
    }
  }

  Future<void> _pickTime() async {
    if (_eventDate == null) {
      await _pickDate();
      if (_eventDate == null || !mounted) return;
    }
    final picked = await showTimePicker(
      context: context,
      initialTime: _eventTime ?? const TimeOfDay(hour: 10, minute: 0),
    );
    if (picked != null && mounted) {
      setState(() => _eventTime = picked);
    }
  }

  String? _validate(ClubInfo club) {
    final title = _titleController.text.trim();
    if (title.isEmpty) return 'Enter a title first.';
    if (title.length > 80) return 'Title must be 80 characters or fewer.';
    if (_placeController.text.trim().length > 80) {
      return 'Place must be 80 characters or fewer.';
    }
    if (_detailsController.text.trim().length > 1000) {
      return 'Details must be 1000 characters or fewer.';
    }
    if (_uploading) return 'Wait for the poster upload to finish.';
    if (_pendingUploadBytes != null && _uploadedPosterId == null) {
      return 'Tap Retry upload to finish uploading your poster.';
    }
    if (_kind == ClubPostKind.poster &&
        !_isEditing &&
        (_uploadedPosterId == null || _uploadedPosterId!.isEmpty)) {
      return 'Upload a 2:1 poster picture first.';
    }
    return null;
  }

  Future<void> _onReviewOrSave(ClubInfo club) async {
    if (_submitting) return;
    final validationError = _validate(club);
    if (validationError != null) {
      setState(() => _errorText = validationError);
      return;
    }
    setState(() => _errorText = null);

    if (_isEditing) {
      await _submitUpdate(club);
      return;
    }

    final confirmed = await showAmraustSheetOrDialog<bool>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Post this for everyone?',
              style: AmraustText.sheetTitle(color: semantic.ink),
            ),
            const SizedBox(height: 14),
            _buildLivePreview(club),
            const SizedBox(height: 16),
            const _ConfirmBullet(
              iconName: 'flag',
              text: 'It shows on the Clubs page right away',
            ),
            if (_kind == ClubPostKind.poster || _hasAttachedPoster) ...[
              const SizedBox(height: 8),
              const _ConfirmBullet(
                iconName: 'home',
                text: 'It slides into the banner on Home',
              ),
            ],
            if (_notify) ...[
              const SizedBox(height: 8),
              _ConfirmBullet(
                iconName: 'bell',
                text: '${club.name} followers get one notification',
              ),
            ],
            const SizedBox(height: 20),
            AmraustButton(
              label: 'Post now',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Keep editing',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    await _submitCreate(club);
  }

  Future<void> _submitCreate(ClubInfo club) async {
    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(clubCoordinatorApiProvider).createPost(
            clubId: club.id,
            kind: _kind,
            title: _titleController.text.trim(),
            details: _detailsController.text.trim(),
            eventAt: _combinedEventAt(),
            hasTime: _eventDate != null && _eventTime != null,
            place: _placeController.text.trim(),
            posterId: _uploadedPosterId,
            notify: _notify,
            requestId: _requestId,
          );
      ref.invalidate(clubPostsProvider);
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('${club.name} post published.')),
      );
      Navigator.of(context).maybePop();
    } on CoordinatorAccessRevokedException catch (e) {
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _errorText = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitUpdate(ClubInfo club) async {
    final existing = widget.editingPost!;
    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(clubCoordinatorApiProvider).updatePost(
            clubId: existing.clubId,
            postId: existing.id,
            title: _titleController.text.trim(),
            details: _detailsController.text.trim(),
            eventAt: _combinedEventAt(),
            hasTime: _eventDate != null && _eventTime != null,
            place: _placeController.text.trim(),
            posterId: _uploadedPosterId,
            removePoster: _kind == ClubPostKind.announcement &&
                _removeExistingPoster &&
                _uploadedPosterId == null,
          );
      ref.invalidate(clubPostsProvider);
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Post updated.')));
      Navigator.of(context).maybePop();
    } on CoordinatorAccessRevokedException catch (e) {
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _errorText = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _buildLivePreview(ClubInfo club) {
    final previewTitle = _titleController.text.trim().isNotEmpty
        ? _titleController.text.trim()
        : (_kind == ClubPostKind.poster
            ? 'Your poster headline'
            : 'Your announcement title');
    final previewDetails = _detailsController.text.trim();
    final eventAt = _combinedEventAt();
    final now = DateTime.now();

    if (_croppedPosterBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AmraustRadii.card),
        child: AspectRatio(
          aspectRatio: 2 / 1,
          child: Image.memory(
            _croppedPosterBytes!,
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    final previewPost = ClubPost(
      id: 'preview',
      clubId: club.id,
      kind: _kind,
      title: previewTitle,
      details: previewDetails,
      eventAt: eventAt,
      hasTime: eventAt != null && _eventTime != null,
      place: _placeController.text.trim(),
      posterUrl: _removeExistingPoster ? null : _existingPosterUrl,
      createdAt: now,
      updatedAt: now,
    );
    return ClubPostArtwork(post: previewPost, club: club);
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final coordClubs =
        ref.watch(myCoordinatedClubsProvider).valueOrNull ??
            const <CoordinatedClub>[];
    final availableClubs = coordClubs.isNotEmpty
        ? coordClubs.map((c) => c.club).toList(growable: false)
        : <ClubInfo>[
            if (_selectedClubId != null)
              ClubInfo.fallbackForId(_selectedClubId!),
          ];

    final activeClubId = _selectedClubId ??
        (availableClubs.isNotEmpty ? availableClubs.first.id : 'austpic');
    final activeClub = availableClubs.firstWhere(
      (c) => c.id == activeClubId,
      orElse: () => ClubInfo.fallbackForId(activeClubId),
    );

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
              _isEditing ? 'Edit post' : 'New post',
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

    final clubAndKindSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_isEditing && availableClubs.isNotEmpty) ...[
          Text(
            'Post for',
            style: AmraustText.style(
              size: 14.5,
              weight: FontWeight.w600,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final club in availableClubs)
                _ClubChoiceChip(
                  club: club,
                  selected: club.id == activeClub.id,
                  onTap: () {
                    setState(() {
                      _selectedClubId = club.id;
                      // Uploaded poster IDs are club-scoped on the server.
                      _uploadedPosterId = null;
                      _croppedPosterBytes = null;
                      _pendingUploadBytes = null;
                      _originalPosterBytes = null;
                      _compressedPosterBytes = null;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (!_isEditing) ...[
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: semantic.tint,
              borderRadius: BorderRadius.circular(AmraustRadii.pill),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _KindTab(
                    label: 'Poster',
                    iconName: 'picture',
                    selected: _kind == ClubPostKind.poster,
                    onTap: () => setState(() => _kind = ClubPostKind.poster),
                  ),
                ),
                Expanded(
                  child: _KindTab(
                    label: 'Announcement',
                    iconName: 'announcement',
                    selected: _kind == ClubPostKind.announcement,
                    onTap: () =>
                        setState(() => _kind = ClubPostKind.announcement),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _buildLivePreview(activeClub),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AmraustButton(
              label: _hasAttachedPoster
                  ? 'Change poster'
                  : (_kind == ClubPostKind.poster
                      ? 'Pick a poster'
                      : 'Add poster (optional)'),
              iconName: 'picture',
              variant: AmraustButtonVariant.secondary,
              compact: true,
              onPressed: _uploading
                  ? null
                  : () => _pickAndCropPoster(activeClub.id),
            ),
            if (!_uploading &&
                _pendingUploadBytes != null &&
                _uploadedPosterId == null)
              AmraustButton(
                label: 'Retry upload',
                variant: AmraustButtonVariant.secondary,
                compact: true,
                onPressed: () =>
                    _uploadProcessedBytes(activeClub.id, _pendingUploadBytes!),
              ),
            if (!_uploading &&
                _kind == ClubPostKind.announcement &&
                _hasAttachedPoster)
              TextButton(
                onPressed: () => setState(() {
                  _croppedPosterBytes = null;
                  _pendingUploadBytes = null;
                  _uploadedPosterId = null;
                  _originalPosterBytes = null;
                  _compressedPosterBytes = null;
                  _removeExistingPoster = true;
                  _errorText = null;
                }),
                style: TextButton.styleFrom(
                  foregroundColor: semantic.danger,
                ),
                child: const Text('Remove poster'),
              ),
            Text(
              _kind == ClubPostKind.poster
                  ? 'Wide picture, 2 to 1 · auto-compressed'
                  : 'Optional 2:1 poster · auto-compressed',
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
            ),
          ],
        ),
        if (_compressionCaption() != null) ...[
          const SizedBox(height: 6),
          Text(
            _compressionCaption()!,
            style: AmraustText.rowSubtitle(color: semantic.action),
          ),
        ],
        if (_uploading) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: _uploadProgress,
                    minHeight: 6,
                    backgroundColor: semantic.progressTrack,
                    valueColor: AlwaysStoppedAnimation<Color>(semantic.fill),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${(_uploadProgress * 100).round()}%',
                style: AmraustText.rowSubtitle(color: semantic.action),
              ),
            ],
          ),
        ],
      ],
    );

    final fieldsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustTextField(
          key: const Key('composer_title_field'),
          controller: _titleController,
          label: 'Title',
          hintText: _kind == ClubPostKind.poster
              ? 'Software Engineering in the AI Era'
              : 'General meeting on Tuesday',
          maxLength: 80,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _PickerTile(
                label: 'Date',
                value: _eventDate != null
                    ? DateFormat('d MMM yyyy').format(_eventDate!)
                    : 'Add a date',
                iconName: 'routine-calendar',
                onTap: _pickDate,
                onClear: _eventDate != null
                    ? () => setState(() {
                          _eventDate = null;
                          _eventTime = null;
                        })
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PickerTile(
                label: 'Time',
                value: _eventTime != null
                    ? _eventTime!.format(context)
                    : 'Add a time',
                iconName: 'timer',
                onTap: _pickTime,
                onClear: _eventTime != null
                    ? () => setState(() => _eventTime = null)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        AmraustTextField(
          key: const Key('composer_place_field'),
          controller: _placeController,
          label: 'Place',
          hintText: 'Room or hall',
          maxLength: 80,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        AmraustTextField(
          key: const Key('composer_details_field'),
          controller: _detailsController,
          label: _kind == ClubPostKind.poster ? 'Details' : 'Message',
          hintText: _kind == ClubPostKind.poster
              ? 'Who is it for? What should they bring?'
              : 'All members are welcome.',
          maxLines: 4,
          maxLength: 1000,
          onChanged: (_) => setState(() {}),
        ),
        if (!_isEditing) ...[
          const SizedBox(height: 14),
          AmraustCard(
            color: semantic.card,
            radius: AmraustRadii.card,
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 6),
              leading: AmraustIcon('bell', size: 22, color: semantic.ink),
              title: 'Notify ${activeClub.name} followers',
              subtitle: 'One notification on their phones',
              trailing: Switch(
                value: _notify,
                onChanged: (v) => setState(() => _notify = v),
              ),
            ),
          ),
        ],
        if (_errorText != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: semantic.dangerTint,
              borderRadius: BorderRadius.circular(AmraustRadii.field),
            ),
            child: Text(
              _errorText!,
              style: AmraustText.rowSubtitle(color: semantic.danger),
            ),
          ),
        ],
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
                  8,
                  AmraustSpacing.pageSide,
                  20,
                ),
                child: isLargeTablet
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: clubAndKindSection),
                          const SizedBox(width: 28),
                          Expanded(flex: 5, child: fieldsSection),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          clubAndKindSection,
                          const SizedBox(height: 16),
                          fieldsSection,
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                10,
                AmraustSpacing.pageSide,
                22,
              ),
              child: Align(
                alignment:
                    isLargeTablet ? Alignment.centerLeft : Alignment.center,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isLargeTablet ? 400 : double.infinity,
                  ),
                  child: AmraustButton(
                    label: _submitting
                        ? 'Saving...'
                        : (_isEditing ? 'Save changes' : 'Review and post'),
                    onPressed: _submitting || _uploading
                        ? null
                        : () => _onReviewOrSave(activeClub),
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

class _ClubChoiceChip extends StatelessWidget {
  const _ClubChoiceChip({
    required this.club,
    required this.selected,
    required this.onTap,
  });

  final ClubInfo club;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Material(
      color: selected ? semantic.surface : semantic.tint,
      borderRadius: BorderRadius.circular(AmraustRadii.field),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.field),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AmraustRadii.field),
            border: Border.all(
              color: selected ? semantic.fill : Colors.transparent,
              width: 1.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClubBrandIconTile(club: club, size: 32),
              const SizedBox(width: 8),
              Text(
                club.name,
                style: AmraustText.chip(color: semantic.ink),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                AmraustIcon('check', size: 16, color: semantic.action),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _KindTab extends StatelessWidget {
  const _KindTab({
    required this.label,
    required this.iconName,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String iconName;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final fg = selected ? Colors.white : semantic.ink;
    return Material(
      color: selected ? semantic.fill : Colors.transparent,
      borderRadius: BorderRadius.circular(AmraustRadii.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.pill),
        child: SizedBox(
          height: AmraustSizes.chipHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AmraustIcon(iconName, size: 18, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.chip(color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.label,
    required this.value,
    required this.iconName,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String value;
  final String iconName;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AmraustText.style(
            size: 14,
            weight: FontWeight.w600,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: semantic.surface,
          borderRadius: BorderRadius.circular(AmraustRadii.field),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AmraustRadii.field),
            child: Container(
              height: AmraustSizes.fieldHeight,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AmraustRadii.field),
                border: Border.all(color: semantic.hairline),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AmraustText.style(
                        size: 15,
                        weight: FontWeight.w500,
                        color: onClear != null
                            ? semantic.ink
                            : semantic.inkMuted,
                      ),
                    ),
                  ),
                  if (onClear != null)
                    GestureDetector(
                      onTap: onClear,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: AmraustIcon(
                          'close',
                          size: 16,
                          color: semantic.inkMuted,
                        ),
                      ),
                    )
                  else
                    AmraustIcon(iconName, size: 18, color: semantic.inkMuted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ConfirmBullet extends StatelessWidget {
  const _ConfirmBullet({
    required this.iconName,
    required this.text,
  });

  final String iconName;
  final String text;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      children: [
        AmraustIcon(iconName, size: 19, color: semantic.action),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: AmraustText.body(color: semantic.ink),
          ),
        ),
      ],
    );
  }
}
