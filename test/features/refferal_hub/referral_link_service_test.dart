import 'package:flutter_test/flutter_test.dart';

import 'package:famhub_app/features/refferal_hub/infrastructure/services/referral_link_service.dart';

void main() {
  group('ReferralLinkService URL contract', () {
    test('builds the canonical share URL', () {
      expect(
        ReferralLinkService.buildReferralUrl('ref-abc123'),
        'https://vunio.co.ke/r/REF-ABC123',
      );
    });

    test('parses canonical and www referral links', () {
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://vunio.co.ke/r/REF-ABC123'),
        ),
        'REF-ABC123',
      );
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://www.vunio.co.ke/r/ref-abc123'),
        ),
        'REF-ABC123',
      );
    });

    test('rejects unrelated hosts and paths', () {
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://example.com/r/REF-ABC123'),
        ),
        isNull,
      );
      expect(
        ReferralLinkService.parseReferralCode(
          Uri.parse('https://vunio.co.ke/referrals/REF-ABC123'),
        ),
        isNull,
      );
    });

    test('normalizes codes without changing the stored link format', () {
      expect(ReferralLinkService.normalizeCode('  ref-abc123 '), 'REF-ABC123');
      expect(ReferralLinkService.normalizeCode(''), isNull);
      expect(ReferralLinkService.normalizeCode('bad code'), isNull);
    });
  });
}
