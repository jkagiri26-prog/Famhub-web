import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Cloudflare Pages rewrites only referral routes to the Flutter app', () {
    final redirects = File('web/_redirects').readAsStringSync();

    expect(redirects, contains('/r/* /index.html 200'));
    expect(
      RegExp(
        r'^\s*/\*\s+/index\.html\s+200\s*$',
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
