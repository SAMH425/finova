import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Entrega un archivo generado: en el celular abre "Compartir" (guardar en Drive, WhatsApp, correo...);
/// en el PC abre el diálogo "Guardar como". Devuelve false si el usuario canceló.
Future<bool> saveOrShareFile({
  required String name,
  required Uint8List bytes,
  required String mime,
  required String label,
}) async {
  if (Platform.isAndroid || Platform.isIOS) {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: mime)],
        subject: name,
      ),
    );
    return true;
  }
  final ext = name.split('.').last;
  final loc = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: label, extensions: [ext]),
    ],
  );
  if (loc == null) return false;
  await File(loc.path).writeAsBytes(bytes, flush: true);
  return true;
}
