import '../config/api_config.dart';
import 'api_client.dart';

/// Motifs de signalement acceptés par `POST /api/tracks/{id}/report`.
enum ReportReason {
  copyright('Droit d\'auteur'),
  illegal('Contenu illégal'),
  hate('Haine ou harcèlement'),
  privacy('Vie privée'),
  other('Autre');

  const ReportReason(this.label);

  /// Libellé affiché à l'utilisateur.
  final String label;

  /// Valeur envoyée à l'API (`copyright`, `illegal`, `hate`, `privacy`, `other`).
  String get apiValue => name;
}

/// Longueur maximale du message, côté API.
const int kReportMessageMax = 2000;

/// Erreur de saisie à afficher avant d'appeler l'API, ou null si tout est valide.
String? validateReport({required ReportReason? reason, required String message}) {
  if (reason == null) return 'Choisis un motif';
  final text = message.trim();
  if (reason == ReportReason.other && text.isEmpty) return 'Explique le problème en quelques mots';
  if (text.length > kReportMessageMax) return 'Message trop long ($kReportMessageMax caractères maximum)';
  return null;
}

/// Issue d'un signalement.
sealed class ReportResult {
  const ReportResult();
}

/// 201 : signalement créé.
class ReportSent extends ReportResult {
  const ReportSent();
}

/// 200 `duplicate` : ce titre est déjà signalé (en cours d'examen).
class ReportDuplicate extends ReportResult {
  const ReportDuplicate();
}

/// 400 : champ invalide ou manquant — [message] vient de l'API.
class ReportInvalid extends ReportResult {
  final String message;
  const ReportInvalid(this.message);
}

/// 404 : titre introuvable.
class ReportNotFound extends ReportResult {
  const ReportNotFound();
}

/// 429 : trop de signalements (10 par heure).
class ReportRateLimited extends ReportResult {
  const ReportRateLimited();
}

/// Tout autre échec (réseau, 401, 5xx…).
class ReportFailed extends ReportResult {
  final String message;
  const ReportFailed(this.message);
}

/// Convertit la réponse HTTP en [ReportResult]. Pure : testable sans réseau.
ReportResult reportResultFrom(ApiResult<dynamic> res) {
  switch (res) {
    case Ok(:final data):
      final duplicate = data is Map && data['duplicate'] == true;
      return duplicate ? const ReportDuplicate() : const ReportSent();
    case Err(:final statusCode, :final message):
      return switch (statusCode) {
        400 => ReportInvalid(message),
        404 => const ReportNotFound(),
        429 => const ReportRateLimited(),
        _ => ReportFailed(message),
      };
  }
}

/// Signalement d'un titre.
class ReportService {
  /// `POST api/tracks/{id}/report` — accès public, jeton facultatif : l'email du
  /// compte est repris par l'API quand l'utilisateur est connecté.
  static Future<ReportResult> send(
    int trackId, {
    required ReportReason reason,
    String message = '',
    String? email,
  }) async {
    final text = message.trim();
    final res = await ApiClient.postUri(
      Uri.parse('${ApiConfig.baseUrl}api/tracks/$trackId/report'),
      body: {
        'reason': reason.apiValue,
        if (text.isNotEmpty) 'message': text,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      },
    );
    return reportResultFrom(res);
  }
}
