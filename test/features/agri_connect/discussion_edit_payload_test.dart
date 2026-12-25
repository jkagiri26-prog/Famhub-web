import 'package:flutter_test/flutter_test.dart';
import 'package:famhub_app/features/agri_connect/infrastructure/data_sources/discussion_remote_data_source.dart';

void main() {
  group('Agri Connect post edit payload', () {
    test('sends only body so the database trigger owns edit metadata', () {
      final payload = buildAgriConnectPostEditPayload('Updated reply text');

      expect(payload, equals({'body': 'Updated reply text'}));
      expect(payload.containsKey('is_edited'), isFalse);
      expect(payload.containsKey('edited_at'), isFalse);
    });

    test('preserves the supplied reply text exactly', () {
      const body = '  Edited reply with spacing  ';

      expect(buildAgriConnectPostEditPayload(body)['body'], body);
    });
  });
}
