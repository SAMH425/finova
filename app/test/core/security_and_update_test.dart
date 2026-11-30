import 'package:finova/core/security/pin_hasher.dart';
import 'package:finova/core/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PinHasher', () {
    test('verifica el PIN correcto y rechaza otros', () {
      final salt = PinHasher.newSalt();
      final hash = PinHasher.hash('2468', salt);
      expect(PinHasher.verify('2468', salt, hash), isTrue);
      expect(PinHasher.verify('2469', salt, hash), isFalse);
      expect(hash, isNot(contains('2468')));
    });

    test('misma clave con distinta sal da hashes distintos', () {
      expect(PinHasher.hash('1234', PinHasher.newSalt()), isNot(PinHasher.hash('1234', PinHasher.newSalt())));
    });

    test('formato de PIN', () {
      expect(PinHasher.isValidPin('123'), isFalse);
      expect(PinHasher.isValidPin('1234'), isTrue);
      expect(PinHasher.isValidPin('123456'), isTrue);
      expect(PinHasher.isValidPin('1234567'), isFalse);
      expect(PinHasher.isValidPin('12a4'), isFalse);
    });
  });

  group('UpdateService', () {
    Map<String, dynamic> release(String tag, {String host = 'https://github.com/'}) => {
      'tag_name': tag,
      'body': 'notas',
      'assets': [
        {'name': 'finova.apk', 'browser_download_url': '${host}SAMH425/finova/releases/download/$tag/finova.apk'},
        {
          'name': 'finova-windows.zip',
          'browser_download_url': '${host}SAMH425/finova/releases/download/$tag/finova-windows.zip',
        },
      ],
    };

    test('lee el número de compilación de la etiqueta', () {
      expect(UpdateService.buildFromTag('v0.3.12'), 12);
      expect(UpdateService.buildFromTag('latest'), isNull);
      expect(UpdateService.buildFromTag('v0.3'), isNull);
    });

    test('ofrece solo versiones más nuevas y el archivo de la plataforma', () {
      final a = UpdateService.parseRelease(release('v0.3.12'), currentBuild: 11, platform: UpdatePlatform.android);
      expect(a?.build, 12);
      expect(a?.downloadUrl, endsWith('finova.apk'));
      final w = UpdateService.parseRelease(release('v0.3.12'), currentBuild: 11, platform: UpdatePlatform.windows);
      expect(w?.downloadUrl, endsWith('finova-windows.zip'));
      expect(
        UpdateService.parseRelease(release('v0.3.12'), currentBuild: 12, platform: UpdatePlatform.android),
        isNull,
      );
      expect(
        UpdateService.parseRelease(release('v0.3.12'), currentBuild: 13, platform: UpdatePlatform.android),
        isNull,
      );
      expect(
        UpdateService.parseRelease(release('v0.3.12'), currentBuild: 1, platform: UpdatePlatform.unsupported),
        isNull,
      );
    });

    test('rechaza descargas fuera de github.com', () {
      expect(
        UpdateService.parseRelease(
          release('v0.3.12', host: 'https://evil.example/'),
          currentBuild: 1,
          platform: UpdatePlatform.android,
        ),
        isNull,
      );
    });

    test('script de Windows espera al proceso, copia y reabre', () {
      final s = UpdateService.windowsUpdateScript(pid: 4321, source: r'C:\tmp\u', target: r'C:\apps\finova');
      expect(s, contains('PID eq 4321'));
      expect(s, contains(r'robocopy "C:\tmp\u" "C:\apps\finova"'));
      expect(s, contains(r'start "" "C:\apps\finova\finova.exe"'));
    });
  });
}
