import 'package:fluxer_app/core/deep_links/path_policy.dart';
import 'package:test/test.dart';

void main() {
  group('parseFluxerAppLinkUri', () {
    test('returns null for malformed app links instead of throwing', () {
      expect(parseFluxerAppLinkUri('fluxer://[x'), isNull);
      expect(parseFluxerAppLinkUri('fluxer://a?x=%E0%A4%A'), isNull);
    });

    test('parses a well-formed app link', () {
      expect(
        parseFluxerAppLinkUri('fluxer://channels/@me')?.path,
        '/channels/@me',
      );
    });
  });

  group('isAllowedDeepLinkPath', () {
    test('allows channel, invite, gift, user, and settings paths', () {
      const allowedPaths = [
        '/channels/@me',
        '/channels/123456789012345678/987654321098765432',
        '/invite/abc',
        '/gift/xyz',
        '/users/123456789012345678',
        '/settings/user',
        '/settings/user?tab=appearance',
        '/notifications',
        '/you',
      ];
      for (final String path in allowedPaths) {
        expect(
          isAllowedDeepLinkPath(Uri.parse('https://web.fluxer.app$path')),
          isTrue,
          reason: path,
        );
      }
    });

    test('ignores root, auth, admin, and infra paths', () {
      for (final String path in _ignoredDeepLinkPaths) {
        expect(
          isAllowedDeepLinkPath(Uri.parse('https://web.fluxer.app$path')),
          isFalse,
          reason: path,
        );
      }
    });

    test('rejects paths with blocklisted characters', () {
      expect(
        isAllowedDeepLinkPath(
          Uri.parse("https://web.fluxer.app/channels/'evil"),
        ),
        isFalse,
      );
    });

    test('allows fluxer:// app protocol URLs', () {
      const allowedFluxerUrls = [
        'fluxer://channels/@me',
        'fluxer://channels/123456789012345678/987654321098765432',
        'fluxer://invite/abc',
        'fluxer://gift/xyz',
        'fluxer://users/123456789012345678',
        'fluxer://settings/user',
        'fluxer://settings/user?tab=appearance',
        'fluxer://notifications',
        'fluxer://you',
        'fluxer:/channels/@me',
      ];
      for (final String url in allowedFluxerUrls) {
        expect(isAllowedDeepLinkPath(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('allows echowire:// app protocol URLs the same way', () {
      const allowedEchowireUrls = [
        'echowire://channels/@me',
        'echowire://channels/123456789012345678/987654321098765432',
        'echowire://invite/abc',
        'echowire://gift/xyz',
        'echowire://users/123456789012345678',
        'echowire://settings/user',
        'echowire://settings/user?tab=appearance',
        'echowire://notifications',
        'echowire://you',
        'echowire:/channels/@me',
      ];
      for (final String url in allowedEchowireUrls) {
        expect(isAllowedDeepLinkPath(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('ignores echowire:// auth and infra paths', () {
      const ignoredEchowireUrls = [
        'echowire://auth/sso/callback?code=1&state=2',
        'echowire://login',
        'echowire://',
      ];
      for (final String url in ignoredEchowireUrls) {
        expect(isAllowedDeepLinkPath(Uri.parse(url)), isFalse, reason: url);
      }
    });

    test('ignores fluxer:// auth and infra paths', () {
      const ignoredFluxerUrls = [
        'fluxer://auth/sso/callback?code=1&state=2',
        'fluxer://login',
        'fluxer://',
      ];
      for (final String url in ignoredFluxerUrls) {
        expect(isAllowedDeepLinkPath(Uri.parse(url)), isFalse, reason: url);
      }
    });
  });

  group('normalizeAppProtocolDeepLinkUri', () {
    test('maps host-style fluxer URLs to path form', () {
      expect(
        normalizeAppProtocolDeepLinkUri(
          Uri.parse('fluxer://channels/@me/123'),
        ).path,
        '/channels/@me/123',
      );
      expect(
        normalizeAppProtocolDeepLinkUri(Uri.parse('fluxer://invite/abc')).path,
        '/invite/abc',
      );
      expect(
        normalizeAppProtocolDeepLinkUri(
          Uri.parse('fluxer://settings/user?tab=appearance'),
        ),
        Uri(path: '/settings/user', queryParameters: {'tab': 'appearance'}),
      );
    });

    test('maps host-style echowire URLs to the same path form', () {
      expect(
        normalizeAppProtocolDeepLinkUri(
          Uri.parse('echowire://channels/@me/123'),
        ).path,
        '/channels/@me/123',
      );
      expect(
        normalizeAppProtocolDeepLinkUri(
          Uri.parse('echowire://invite/abc'),
        ).path,
        '/invite/abc',
      );
      expect(
        normalizeAppProtocolDeepLinkUri(
          Uri.parse('echowire://settings/user?tab=appearance'),
        ),
        Uri(path: '/settings/user', queryParameters: {'tab': 'appearance'}),
      );
    });

    test('does not treat a different scheme as ours', () {
      final Uri uri = Uri.parse('discord://invite/abc');
      expect(normalizeAppProtocolDeepLinkUri(uri), uri);
    });

    test('leaves https URLs unchanged', () {
      final Uri uri = Uri.parse('https://web.fluxer.app/channels/@me');
      expect(normalizeAppProtocolDeepLinkUri(uri), uri);
    });
  });

  group('normalizeInviteDeepLinkUri', () {
    test('maps echowire.org short links to invite paths', () {
      expect(
        normalizeInviteDeepLinkUri(Uri.parse('https://echowire.org/abcd')).path,
        '/invite/abcd',
      );
      expect(
        normalizeInviteDeepLinkUri(
          Uri.parse('https://echowire.org/invite/abcd'),
        ).path,
        '/invite/abcd',
      );
      expect(
        normalizeIncomingDeepLinkUri(
          Uri.parse('https://web.fluxer.app/invite/abcd'),
        ).path,
        '/invite/abcd',
      );
    });

    test('allows echowire.org short links through isAllowedDeepLinkPath', () {
      expect(
        isAllowedDeepLinkPath(Uri.parse('https://echowire.org/abcd')),
        isTrue,
      );
    });

    test('does not treat fluxer.gg as a short link host', () {
      expect(
        normalizeInviteDeepLinkUri(Uri.parse('https://fluxer.gg/abcd')).path,
        '/abcd',
      );
      expect(
        isAllowedDeepLinkPath(Uri.parse('https://fluxer.gg/abcd')),
        isFalse,
      );
    });
  });

  group('isOfficialLinkForOtherInstance', () {
    test('sends official links to the browser on a self-hosted instance', () {
      for (final String url in <String>[
        'https://fluxer.com/invite/abcd',
        'https://FLUXER.APP/channels/@me',
        'https://canary.fluxer.com/gift/xyz',
        // echowire: our short-link host is echowire.org, not fluxer.gg.
        'https://echowire.org/abcd',
      ]) {
        expect(
          isOfficialLinkForOtherInstance(
            Uri.parse(url),
            instanceWebAppBase: 'https://chat.example.org',
          ),
          isTrue,
          reason: url,
        );
      }
    });

    test('routes official links in the app on an official instance', () {
      for (final String base in <String>[
        'https://fluxer.com/app',
        'https://web.fluxer.app',
        'https://web.canary.fluxer.com',
      ]) {
        expect(
          isOfficialLinkForOtherInstance(
            Uri.parse('https://fluxer.com/invite/abcd'),
            instanceWebAppBase: base,
          ),
          isFalse,
          reason: base,
        );
      }
    });

    test('ignores own instance links and app protocol links', () {
      for (final String url in <String>[
        'https://chat.example.org/invite/abcd',
        'fluxer://invite/abcd',
        '/channels/@me',
      ]) {
        expect(
          isOfficialLinkForOtherInstance(
            Uri.parse(url),
            instanceWebAppBase: 'https://chat.example.org',
          ),
          isFalse,
          reason: url,
        );
      }
    });
  });

  group('isUnofficialLinkForOtherInstance', () {
    test('sends links from another self-hosted instance to the browser', () {
      for (final String base in <String>[
        'https://web.fluxer.app',
        'https://chat.example.org',
      ]) {
        expect(
          isUnofficialLinkForOtherInstance(
            Uri.parse('https://other.example.net/channels/123/456'),
            instanceWebAppBase: base,
          ),
          isTrue,
          reason: base,
        );
      }
    });

    test(
      'routes own instance, official, and app protocol links in the app',
      () {
        for (final String url in <String>[
          'https://CHAT.example.org/channels/123/456',
          'https://echowire.org/channels/@me',
          'https://echowire.org/abcd',
          'fluxer://channels/@me',
          '/channels/@me',
        ]) {
          expect(
            isUnofficialLinkForOtherInstance(
              Uri.parse(url),
              instanceWebAppBase: 'https://chat.example.org',
            ),
            isFalse,
            reason: url,
          );
        }
      },
    );
  });

  group('normalizeDeepLinkPath', () {
    test('trims trailing slashes and preserves root', () {
      expect(normalizeDeepLinkPath('/channels/@me/'), '/channels/@me');
      expect(normalizeDeepLinkPath('/'), '/');
      expect(normalizeDeepLinkPath(''), '/');
    });
  });

  group('isFluxerOAuthDeepLinkUri', () {
    test('matches oauth authorize paths on official Fluxer web hosts', () {
      const oauthUrls = <String>[
        'https://web.fluxer.app/oauth2/authorize?client_id=abc',
        'https://fluxer.app/oauth2/authorize?client_id=abc',
        'https://web.canary.fluxer.app/oauth2/authorize',
        'https://web.canary.fluxer.com/oauth2/authorize/consent',
      ];
      for (final String url in oauthUrls) {
        expect(isFluxerOAuthDeepLinkUri(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('does not match fluxer:// oauth URLs', () {
      expect(
        isFluxerOAuthDeepLinkUri(
          Uri.parse('fluxer://oauth2/authorize?client_id=abc'),
        ),
        isFalse,
      );
    });

    test('matches self-hosted instance web app host', () {
      expect(
        isFluxerOAuthDeepLinkUri(
          Uri.parse('https://chat.example.com/oauth2/authorize'),
          instanceWebAppBase: 'https://chat.example.com',
        ),
        isTrue,
      );
    });

    test('does not match oauth paths on unrelated hosts', () {
      expect(
        isFluxerOAuthDeepLinkUri(
          Uri.parse('https://evil.com/oauth2/authorize'),
        ),
        isFalse,
      );
    });

    test('does not match non-oauth paths on Fluxer hosts', () {
      expect(
        isFluxerOAuthDeepLinkUri(
          Uri.parse('https://web.fluxer.app/channels/@me'),
        ),
        isFalse,
      );
    });
  });

  group('app protocol schemes', () {
    test('answers to echowire and keeps fluxer, and still writes fluxer', () {
      expect(appProtocolSchemes, {'echowire', 'fluxer'});
      expect(appProtocolScheme, 'fluxer');
    });

    test('recognises either scheme case-insensitively and nothing else', () {
      expect(isAppProtocolScheme('echowire'), isTrue);
      expect(isAppProtocolScheme('FLUXER'), isTrue);
      expect(isAppProtocolScheme('https'), isFalse);
      expect(isAppProtocolScheme('echowirex'), isFalse);
    });

    test('finds the scheme a link starts with', () {
      expect(appProtocolSchemeOf('echowire://invite/abc'), 'echowire');
      expect(appProtocolSchemeOf('fluxer:/channels/@me'), 'fluxer');
      expect(appProtocolSchemeOf('Echowire:gift/xyz'), 'echowire');
      expect(appProtocolSchemeOf('https://echowire.org/invite/abc'), isNull);
      expect(appProtocolSchemeOf('echowirex://invite/abc'), isNull);
    });
  });
}

const List<String> _ignoredDeepLinkPaths = [
  '/',
  '/authorize-ip',
  '/login',
  '/register',
  '/forgot',
  '/verify',
  '/wasntme',
  '/pending',
  '/oauth2/authorize',
  '/auth/sso/callback',
  '/report',
  '/admin',
  '/premium-callback',
  '/connection-callback',
  '/theme-studio',
  '/theme/my-theme',
  '/bookmarks',
  '/mentions',
  '/settings/guild/123',
  '/.well-known/fluxer',
  '/_health',
];
