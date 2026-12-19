import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Cloudflare Pages uses its automatic SPA fallback for referral routes', () {
    final redirects = File('web/_redirects').readAsStringSync();

    // Cloudflare Pages serves index.html for unmatched routes when no root
    // 404.html exists. An explicit /r/* rewrite is unnecessary and is ignored
    // by Pages as an infinite loop.
    expect(redirects, isNot(contains('/r/* /index.html 200')));
    expect(
      RegExp(
        r'^\\s*/\\*\\s+/index\\.html\\s+200\\s*$',
        multiLine: true,
      ).hasMatch(redirects),
      isFalse,
    );
  });

  test('App Link and Universal Link association files are present', () {
    expect(File('web/.well-known/assetlinks.json').existsSync(), isTrue);
    expect(
      File('web/.well-known/apple-app-site-association').existsSync(),
      isTrue,
    );

    final headers = File('web/_headers').readAsStringSync();
    expect(headers, contains('/.well-known/apple-app-site-association'));
    expect(headers, contains('/.well-known/assetlinks.json'));
  });
}
