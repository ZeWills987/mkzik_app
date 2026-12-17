import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkzik_app/models/track.dart';
import 'package:mkzik_app/services/api_client.dart';
import 'package:mkzik_app/services/report_service.dart';
import 'package:mkzik_app/widgets/report_sheet.dart';

Track _t({int? apiId = 7, String source = '', bool inMkzik = false}) => Track(
      id: 'x',
      apiId: apiId,
      title: 'Nocturne',
      artist: 'PNM',
      coverUrl: '',
      duration: Duration.zero,
      audioUrl: '',
      source: source,
      inMkzik: inMkzik,
    );

void main() {
  group('reportResultFrom', () {
    test('201 → envoyé', () {
      expect(reportResultFrom(const Ok({'id': 1, 'status': 'open'})), isA<ReportSent>());
    });

    test('200 duplicate → déjà signalé', () {
      expect(reportResultFrom(const Ok({'id': 1, 'status': 'open', 'duplicate': true})), isA<ReportDuplicate>());
    });

    test('400 → invalide avec le message de l\'API', () {
      final r = reportResultFrom(const Err('Le message est obligatoire', statusCode: 400));
      expect(r, isA<ReportInvalid>());
      expect((r as ReportInvalid).message, 'Le message est obligatoire');
    });

    test('404 → introuvable, 429 → trop de signalements', () {
      expect(reportResultFrom(const Err('x', statusCode: 404)), isA<ReportNotFound>());
      expect(reportResultFrom(const Err('x', statusCode: 429)), isA<ReportRateLimited>());
    });

    test('réseau, 401 et 5xx → échec avec message', () {
      expect(reportResultFrom(const Err('Connexion au serveur impossible')), isA<ReportFailed>());
      expect(reportResultFrom(const Err('Erreur 401', statusCode: 401)), isA<ReportFailed>());
      expect(reportResultFrom(const Err('Erreur 502', statusCode: 502)), isA<ReportFailed>());
    });
  });

  group('validateReport', () {
    test('sans motif → erreur', () {
      expect(validateReport(reason: null, message: ''), isNotNull);
    });

    test('motif simple : message facultatif', () {
      expect(validateReport(reason: ReportReason.copyright, message: ''), isNull);
    });

    test('« Autre » : message obligatoire (espaces ignorés)', () {
      expect(validateReport(reason: ReportReason.other, message: '   '), isNotNull);
      expect(validateReport(reason: ReportReason.other, message: 'Contenu douteux'), isNull);
    });

    test('2000 caractères max', () {
      expect(validateReport(reason: ReportReason.hate, message: 'a' * kReportMessageMax), isNull);
      expect(validateReport(reason: ReportReason.hate, message: 'a' * (kReportMessageMax + 1)), isNotNull);
    });

    test('les valeurs envoyées à l\'API sont celles du contrat', () {
      expect([for (final r in ReportReason.values) r.apiValue], ['copyright', 'illegal', 'hate', 'privacy', 'other']);
    });
  });

  group('canReportTrack', () {
    test('titre Mkzik avec id → oui', () => expect(canReportTrack(_t()), isTrue));
    test('sans id → non', () => expect(canReportTrack(_t(apiId: null)), isFalse));
    test('externe non importé → non', () => expect(canReportTrack(_t(source: 'ytm')), isFalse));
    test('externe déjà importé → oui', () => expect(canReportTrack(_t(source: 'ytm', inMkzik: true)), isTrue));
  });

  group('formulaire', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(onPressed: () => showReportSheet(context, _t()), child: const Text('ouvrir')),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
    }

    bool sendEnabled(WidgetTester tester) =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Envoyer')).onPressed != null;

    testWidgets('Envoyer reste grisé sans motif, puis s\'active', (tester) async {
      await open(tester);
      expect(find.text('Signaler ce titre'), findsOneWidget);
      expect(sendEnabled(tester), isFalse);

      await tester.tap(find.text('Droit d\'auteur'));
      await tester.pump();
      expect(sendEnabled(tester), isTrue);
    });

    testWidgets('« Autre » exige un message', (tester) async {
      await open(tester);
      await tester.tap(find.text('Autre'));
      await tester.pump();
      expect(sendEnabled(tester), isFalse);

      await tester.enterText(find.byType(TextField), 'Contenu douteux');
      await tester.pump();
      expect(sendEnabled(tester), isTrue);
    });
  });
}
