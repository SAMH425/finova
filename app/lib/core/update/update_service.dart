import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../error/failure.dart';

/// Versión publicada en GitHub Releases.
class UpdateInfo {
  const UpdateInfo({required this.build, required this.version, required this.downloadUrl, required this.notes});
  final int build;
  final String version;
  final String downloadUrl;
  final String notes;
}

enum UpdatePlatform { android, windows, unsupported }

/// Busca e instala actualizaciones desde las releases públicas del repositorio.
/// Solo se conecta a github.com: ningún dato financiero sale del dispositivo.
class UpdateService {
  UpdateService({http.Client? client, this.repo = 'SAMH425/finova'}) : _http = client ?? http.Client();

  final http.Client _http;
  final String repo;

  static UpdatePlatform get platform => Platform.isAndroid
      ? UpdatePlatform.android
      : (Platform.isWindows ? UpdatePlatform.windows : UpdatePlatform.unsupported);

  /// Número de compilación desde la etiqueta `v0.3.<build>` (la CI usa el número de ejecución).
  static int? buildFromTag(String tag) {
    final m = RegExp(r'^v\d+\.\d+\.(\d+)$').firstMatch(tag.trim());
    return m == null ? null : int.parse(m.group(1)!);
  }

  static String? assetNameFor(UpdatePlatform p) => switch (p) {
    UpdatePlatform.android => 'finova.apk',
    UpdatePlatform.windows => 'finova-windows.zip',
    UpdatePlatform.unsupported => null,
  };

  /// Interpreta la respuesta de `releases/latest`. Devuelve null si no hay nada más nuevo.
  static UpdateInfo? parseRelease(
    Map<String, dynamic> json, {
    required int currentBuild,
    required UpdatePlatform platform,
  }) {
    final tag = json['tag_name'] as String? ?? '';
    final build = buildFromTag(tag);
    final asset = assetNameFor(platform);
    if (build == null || asset == null || build <= currentBuild) return null;
    final assets = (json['assets'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final match = assets.where((a) => a['name'] == asset).firstOrNull;
    final url = match?['browser_download_url'] as String?;
    if (url == null || !url.startsWith('https://github.com/')) return null;
    return UpdateInfo(build: build, version: tag.substring(1), downloadUrl: url, notes: json['body'] as String? ?? '');
  }

  Future<int> currentBuild() async => int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;

  Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

  Future<Result<UpdateInfo?>> check() async {
    if (platform == UpdatePlatform.unsupported) return const Ok(null);
    try {
      final res = await _http
          .get(
            Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 404) return const Ok(null);
      if (res.statusCode != 200) return Err(UnexpectedFailure('GitHub respondió ${res.statusCode}.'));
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return Ok(parseRelease(json, currentBuild: await currentBuild(), platform: platform));
    } on TimeoutException {
      return const Err(NetworkFailure());
    } on SocketException {
      return const Err(NetworkFailure());
    } on http.ClientException {
      return const Err(NetworkFailure());
    } catch (e) {
      return Err(UnexpectedFailure('No se pudo buscar actualizaciones.', e));
    }
  }

  /// Descarga e inicia la instalación. [onProgress] recibe 0..1 (o null si el tamaño es desconocido).
  Future<Result<void>> install(UpdateInfo info, {void Function(double?)? onProgress}) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}${assetNameFor(platform)}');
      final req = await _http.send(http.Request('GET', Uri.parse(info.downloadUrl)));
      if (req.statusCode != 200) return Err(UnexpectedFailure('Descarga fallida (${req.statusCode}).'));
      final total = req.contentLength;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in req.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(total == null || total == 0 ? null : received / total);
      }
      await sink.close();

      return await switch (platform) {
        UpdatePlatform.android => _installAndroid(file),
        UpdatePlatform.windows => _installWindows(file, dir),
        UpdatePlatform.unsupported => Future.value(
          const Err<void>(UnexpectedFailure('Plataforma sin actualizaciones automáticas.')),
        ),
      };
    } on SocketException {
      return const Err(NetworkFailure());
    } on http.ClientException {
      return const Err(NetworkFailure());
    } catch (e) {
      return Err(UnexpectedFailure('No se pudo instalar la actualización.', e));
    }
  }

  Future<Result<void>> _installAndroid(File apk) async {
    // Abre el instalador del sistema; Android pide confirmación y, la primera vez,
    // permiso para "instalar apps desconocidas" desde FINOVA.
    final r = await OpenFilex.open(apk.path, type: 'application/vnd.android.package-archive');
    return r.type == ResultType.done
        ? const Ok(null)
        : Err(UnexpectedFailure('No se pudo abrir el instalador: ${r.message}'));
  }

  Future<Result<void>> _installWindows(File zip, Directory tmp) async {
    final target = File(Platform.resolvedExecutable).parent.path;
    final staging = Directory('${tmp.path}\\finova_update');
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    await extractFileToDisk(zip.path, staging.path);
    if (!File('${staging.path}\\finova.exe').existsSync()) {
      return const Err(UnexpectedFailure('El paquete descargado no contiene finova.exe.'));
    }
    // Script que espera a que FINOVA se cierre, copia los archivos nuevos y la vuelve a abrir.
    final script = File('${tmp.path}\\finova_update.cmd');
    await script.writeAsString(windowsUpdateScript(pid: pid, source: staging.path, target: target));
    await Process.start('cmd', ['/c', script.path], mode: ProcessStartMode.detached);
    exit(0);
  }

  static String windowsUpdateScript({required int pid, required String source, required String target}) =>
      '@echo off\r\n'
      ':wait\r\n'
      'tasklist /FI "PID eq $pid" 2>nul | find "$pid" >nul && (timeout /t 1 /nobreak >nul & goto wait)\r\n'
      'robocopy "$source" "$target" /E /NFL /NDL /NJH /NJS /NP >nul\r\n'
      'start "" "$target\\finova.exe"\r\n'
      'rmdir /S /Q "$source"\r\n'
      '(goto) 2>nul & del "%~f0"\r\n';
}
