import 'dart:typed_data';

import 'package:feather_icons/feather_icons.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../context/job_match_provider.dart';
import '../../context/resume_provider.dart';
import '../../core/models/resume_model.dart';
import '../../core/notifications.dart';
import '../../core/theme.dart';

enum JdSource { link, pdf, paste }

class JobMatchForm extends StatefulWidget {
  const JobMatchForm({
    super.key,
    required this.onAnalysis,
    required this.pasteRequest,
  });

  final ValueChanged<String> onAnalysis;
  final int pasteRequest;

  @override
  State<JobMatchForm> createState() => _JobMatchFormState();
}

class _JobMatchFormState extends State<JobMatchForm> {
  final _urlController = TextEditingController();
  final _pasteController = TextEditingController();
  late JdSource _source = widget.pasteRequest > 0
      ? JdSource.paste
      : JdSource.link;
  String? _selectedResumeId;
  Uint8List? _pdfBytes;
  String? _pdfFileName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ResumeProvider>().fetchResumes();
    });
  }

  @override
  void didUpdateWidget(covariant JobMatchForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pasteRequest != oldWidget.pasteRequest) _source = JdSource.paste;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _pasteController.dispose();
    super.dispose();
  }

  Future<void> _pickPdf() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true, // read bytes so it works on web + mobile
      );
      if (!mounted) return;
      if (res == null || res.files.isEmpty) return;
      final file = res.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        Notify.error(context, 'Could not read that file. Try again.');
        return;
      }
      if (bytes.length > 10 * 1024 * 1024) {
        if (mounted) Notify.error(context, "PDF is too large (max 10 MB).");
        return;
      }
      setState(() {
        _pdfBytes = bytes;
        _pdfFileName = file.name;
      });
    } catch (e) {
      if (mounted) Notify.error(context, "Could not pick a file.");
    }
  }

  Future<void> _analyze(ResumeModel? resume) async {
    if (resume == null) return;
    final match = context.read<JobMatchProvider>();
    final input = <String, dynamic>{'resumeId': resume.resumeId};
    switch (_source) {
      case JdSource.paste:
        final text = _pasteController.text.trim();
        if (text.length < 100) {
          Notify.error(
            context,
            'Paste the full job description (at least 100 characters).',
          );
          return;
        }
        input['jobText'] = text;
      case JdSource.pdf:
        if (_pdfBytes == null) {
          Notify.error(context, 'Choose a PDF first.');
          return;
        }
      case JdSource.link:
        final url = _urlController.text.trim();
        final uri = Uri.tryParse(url);
        if (uri == null ||
            !uri.hasAuthority ||
            !['http', 'https'].contains(uri.scheme)) {
          Notify.error(context, 'Enter a valid job posting link.');
          return;
        }
        input['jobUrl'] = url;
    }
    FocusScope.of(context).unfocus();
    final id = await match.analyze(
      input,
      pdfName: _source == JdSource.pdf ? _pdfFileName : null,
      pdfBytes: _source == JdSource.pdf ? _pdfBytes : null,
    );
    if (mounted && id != null) widget.onAnalysis(id);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppThemeColors.of(context);
    final match = context.watch<JobMatchProvider>();
    final resumesProvider = context.watch<ResumeProvider>();
    final resumes = resumesProvider.resumes
        .where((resume) => resume.status == ResumeStatus.parsed)
        .toList();
    final selectedId =
        _selectedResumeId ?? resumesProvider.activeResume?.resumeId;
    final selected =
        resumes.where((resume) => resume.resumeId == selectedId).firstOrNull ??
        resumes.firstOrNull;
    final busy = match.submitting;
    final formAccent = t.isDark ? const Color(0xFFB6D9CB) : t.primary;
    final surface = t.isDark ? t.bg.withValues(alpha: 0.36) : t.inputBg;
    final selectedSurface = t.primary.withValues(alpha: t.isDark ? 0.26 : 0.10);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.isDark ? t.bgTertiary.withValues(alpha: 0.76) : t.bgSecondary,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: t.isDark ? t.text.withValues(alpha: 0.30) : t.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 0; i < JdSource.values.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _choice(
                      label: const ['Link', 'PDF', 'Paste'][i],
                      selected: _source == JdSource.values[i],
                      surface: surface,
                      selectedSurface: selectedSurface,
                      accent: formAccent,
                      minHeight: 44,
                      onTap: busy
                          ? null
                          : () => setState(() => _source = JdSource.values[i]),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 13),
            if (_source == JdSource.pdf)
              OutlinedButton.icon(
                onPressed: busy ? null : _pickPdf,
                icon: Icon(
                  _pdfBytes == null
                      ? FeatherIcons.uploadCloud
                      : FeatherIcons.fileText,
                  size: 16,
                ),
                label: Text(
                  _pdfFileName ?? 'Choose a job description PDF',
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: formAccent,
                  minimumSize: const Size.fromHeight(49),
                  side: BorderSide(color: t.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  backgroundColor: surface,
                ),
              )
            else
              TextField(
                controller: _source == JdSource.link
                    ? _urlController
                    : _pasteController,
                enabled: !busy,
                keyboardType: _source == JdSource.link
                    ? TextInputType.url
                    : TextInputType.multiline,
                maxLines: _source == JdSource.link ? 1 : 5,
                style: TextStyle(color: t.text, fontSize: 13),
                decoration: InputDecoration(
                  hintText: _source == JdSource.link
                      ? 'https://company.com/careers/job-id'
                      : 'Paste the full job description',
                  hintStyle: TextStyle(color: t.textSecondary, fontSize: 13),
                  filled: true,
                  fillColor: surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 16,
                  ),
                  prefixIcon: Icon(
                    _source == JdSource.link
                        ? FeatherIcons.link
                        : FeatherIcons.clipboard,
                    size: 16,
                    color: formAccent,
                  ),
                ),
              ),
            const SizedBox(height: 15),
            Text(
              'RESUME',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(height: 5),
            if (resumes.isEmpty)
              if (resumesProvider.isLoading)
                LinearProgressIndicator(
                  color: formAccent,
                  semanticsLabel: 'Loading resumes',
                )
              else if (resumesProvider.error case final error?)
                _inlineRetry(t, error, resumesProvider.fetchResumes)
              else
                TextButton(
                  onPressed: () async {
                    await context.push('/resume/upload');
                    if (mounted) resumesProvider.fetchResumes();
                  },
                  style: TextButton.styleFrom(foregroundColor: formAccent),
                  child: const Text('Upload a resume'),
                )
            else
              for (final resume in resumes) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 225),
                  child: _choice(
                    label: resume.fileName,
                    icon: FeatherIcons.fileText,
                    selected: resume.resumeId == selected?.resumeId,
                    surface: surface,
                    selectedSurface: selectedSurface,
                    accent: formAccent,
                    minHeight: 44,
                    onTap: busy
                        ? null
                        : () => setState(
                            () => _selectedResumeId = resume.resumeId,
                          ),
                  ),
                ),
                if (resume != resumes.last) const SizedBox(height: 3),
              ],
            const SizedBox(height: 15),
            if (match.error case final error?) ...[
              Text(
                error,
                style: TextStyle(color: t.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton(
              onPressed: busy || selected == null
                  ? null
                  : () => _analyze(selected),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: t.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: t.primary.withValues(alpha: 0.38),
                disabledForegroundColor: t.textSecondary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                  side: BorderSide(color: formAccent.withValues(alpha: 0.18)),
                ),
              ),
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Submitting analysis',
                      ),
                    )
                  : const Text(
                      'Analyze Match',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inlineRetry(AppThemeColors t, String message, VoidCallback onRetry) =>
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(message, style: TextStyle(color: t.textSecondary, fontSize: 13)),
          TextButton(onPressed: onRetry, child: const Text('Retry resumes')),
        ],
      );

  Widget _choice({
    required String label,
    required bool selected,
    required double minHeight,
    required Color surface,
    required Color selectedSurface,
    required Color accent,
    required VoidCallback? onTap,
    IconData? icon,
  }) {
    final t = AppThemeColors.of(context);
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(0, minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          backgroundColor: selected ? selectedSurface : surface,
          foregroundColor: selected ? accent : t.textSecondary,
          side: BorderSide(
            color: selected ? accent.withValues(alpha: 0.30) : t.border,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        child: icon == null
            ? Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
