import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/track.dart';
import '../providers/notice_provider.dart';
import '../services/report_service.dart';
import '../theme/app_theme.dart';
import 'adaptive_sheet.dart';

/// Un titre peut être signalé s'il existe chez Symfony (id numérique) : les
/// externes non importés n'en ont pas.
bool canReportTrack(Track track) => track.apiId != null && track.isSymfonyPlayable;

/// Ouvre le formulaire de signalement d'un titre.
Future<void> showReportSheet(BuildContext context, Track track) {
  return showAdaptiveSheet<void>(
    context: context,
    tall: true,
    builder: (_) => _ReportSheet(track: track),
  );
}

class _ReportSheet extends ConsumerStatefulWidget {
  final Track track;
  const _ReportSheet({required this.track});

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _message = TextEditingController();
  ReportReason? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  bool get _valid => validateReport(reason: _reason, message: _message.text) == null;

  Future<void> _submit() async {
    final problem = validateReport(reason: _reason, message: _message.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await ReportService.send(widget.track.apiId!, reason: _reason!, message: _message.text);
    if (!mounted) return;
    final notices = ref.read(noticeProvider.notifier);
    switch (result) {
      case ReportSent():
        Navigator.pop(context);
        notices.show('Signalement envoyé, merci');
      case ReportDuplicate():
        Navigator.pop(context);
        notices.show('Tu as déjà signalé ce titre, il est en cours d\'examen');
      case ReportInvalid(:final message):
        _fail(message);
      case ReportNotFound():
        _fail('Titre introuvable : il a peut-être été supprimé.');
      case ReportRateLimited():
        _fail('Trop de signalements pour le moment, réessaie plus tard.');
      case ReportFailed(:final message):
        _fail(message);
    }
  }

  void _fail(String message) => setState(() {
        _sending = false;
        _error = message;
      });

  @override
  Widget build(BuildContext context) {
    final length = _message.text.trim().length;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                    width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 16),
              const Text('Signaler ce titre',
                  style: TextStyle(color: kTextPrimary, fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('« ${widget.track.title} »',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kTextSecondary, fontSize: 13)),
              const SizedBox(height: 14),
              for (final r in ReportReason.values)
                InkWell(
                  onTap: _sending ? null : () => setState(() => _reason = r),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                    child: Row(
                      children: [
                        Icon(_reason == r ? Icons.radio_button_checked : Icons.radio_button_off,
                            color: _reason == r ? kAccent : kTextSecondary, size: 22),
                        const SizedBox(width: 14),
                        Text(r.label, style: const TextStyle(color: kTextPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _message,
                enabled: !_sending,
                maxLines: 4,
                minLines: 3,
                maxLength: kReportMessageMax,
                onChanged: (_) => setState(() => _error = null),
                style: const TextStyle(color: kTextPrimary, fontSize: 14),
                cursorColor: kAccent,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: _reason == ReportReason.other ? 'Explique le problème' : 'Détails (facultatif)',
                  hintStyle: const TextStyle(color: kTextSecondary),
                  counterText: '$length / $kReportMessageMax',
                  counterStyle: const TextStyle(color: kTextSecondary, fontSize: 11),
                  filled: true,
                  fillColor: kCardAlt,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(_error!, style: const TextStyle(color: kErrorText, fontSize: 12.5)),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: (_sending || !_valid) ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: kAccent,
                    disabledBackgroundColor: kAccent.withValues(alpha: 0.35),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40)),
                  ),
                  child: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Envoyer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
