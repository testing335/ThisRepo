import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:park_n_charge/core/domain.dart';
import 'package:park_n_charge/core/session.dart';
import 'package:park_n_charge/core/theme.dart';
import 'package:park_n_charge/data/api.dart';
import 'package:park_n_charge/features/account.dart';

class _ProviderTestApi extends PncApi {
  Json application;
  final List<String> commands = [];
  Json? lastSavePayload;

  _ProviderTestApi({required this.application})
      : super(
          SupabaseClient(
            'https://example.supabase.co',
            'anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'anon-key',
        );

  @override
  Future<dynamic> read(String action, [Json data = const {}]) async {
    if (action == 'provider_application') return application;
    return {};
  }

  @override
  Future<dynamic> command(String action, Json data, {String? requestId}) async {
    commands.add(action);
    if (action == 'save_provider') {
      lastSavePayload = Map<String, dynamic>.from(data);
      application = {
        ...application,
        'id': application['id'] ?? 'app-1',
        'status': 'draft',
        'revision': (whole(application['revision'])) + 1,
        ...data,
        'files': application['files'] ?? <Json>[],
        'history': application['history'] ?? <Json>[],
      };
      return {'id': application['id']};
    }
    if (action == 'submit_provider') {
      application = {
        ...application,
        'status': 'pending',
        'submitted_at': DateTime.now().toUtc().toIso8601String(),
      };
      return {'id': application['id'], 'status': 'pending'};
    }
    return {};
  }
}

Widget _wrap(AppController controller, Widget child) => AppScope(
      controller: controller,
      child: MaterialApp(
        theme: appTheme(Brightness.dark),
        home: child,
      ),
    );

void main() {
  testWidgets(
    'Become a Provider collects phone, CNIC, area details, photos, and liability consent before enabling submit',
    (tester) async {
      final api = _ProviderTestApi(
        application: {
          'id': 'app-1',
          'status': 'draft',
          'revision': 1,
          'legal_name': 'Ayesha Khan',
          'phone': '+92 300 1234567',
          'identity_number': '35202-1234567-1',
          'permission_description':
              'Covered 2-bay driveway in Gulberg III with 7kW Type 2 charger.',
          'liability_consent': false,
          'files': [
            {
              'id': 'f-area',
              'category': 'resource',
              'mime_type': 'image/jpeg',
              'size_bytes': 245760,
              'scan_status': 'clean',
              'superseded_at': null,
              'removed_at': null,
            },
            {
              'id': 'f-cnic',
              'category': 'identity',
              'mime_type': 'image/jpeg',
              'size_bytes': 184320,
              'scan_status': 'clean',
              'superseded_at': null,
              'removed_at': null,
            },
            {
              'id': 'f-permission',
              'category': 'permission',
              'mime_type': 'application/pdf',
              'size_bytes': 98304,
              'scan_status': 'clean',
              'superseded_at': null,
              'removed_at': null,
            },
          ],
          'history': <Json>[],
        },
      );
      final controller = AppController(api);
      controller.profile = {
        'id': 'user-1',
        'display_name': 'Ayesha Khan',
        'city': 'Lahore',
      };

      await tester.pumpWidget(
        _wrap(controller, const ProviderApplicationPage()),
      );
      await tester.pumpAndSettle();

      // Verify all key fields & upload slots are present
      expect(find.byKey(const ValueKey('provider-legal-name')), findsOneWidget);
      expect(find.byKey(const ValueKey('provider-phone')), findsOneWidget);
      expect(find.byKey(const ValueKey('provider-cnic')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('provider-area-details')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('upload-area-photo')), findsOneWidget);
      expect(find.byKey(const ValueKey('upload-cnic-photo')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('provider-liability-checkbox')),
        findsOneWidget,
      );

      // Submit button must be disabled while liability consent is unchecked
      final submitFinder = find.byKey(const ValueKey('provider-submit-request'));
      await tester.ensureVisible(submitFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submitFinder).onPressed, isNull);

      // Check the Consent & Liability checkbox
      final checkboxFinder =
          find.byKey(const ValueKey('provider-liability-checkbox'));
      await tester.ensureVisible(checkboxFinder);
      await tester.pumpAndSettle();
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();

      // Submit button should now be enabled
      await tester.ensureVisible(submitFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submitFinder).onPressed, isNotNull);

      // Tap submit and verify save_provider (with phone + liability_consent) + submit_provider fire
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(api.commands, containsAllInOrder(['save_provider', 'submit_provider']));
      expect(api.lastSavePayload?['phone'], '+92 300 1234567');
      expect(api.lastSavePayload?['identity_number'], '35202-1234567-1');
      expect(api.lastSavePayload?['liability_consent'], isTrue);
    },
  );
}
