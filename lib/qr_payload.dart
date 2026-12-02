import 'dart:convert';
import 'dart:math';

/// Versioned, integrity-checked QR data shared by sheet generation and scanning.
class SheetQrPayload {
  final String examId;
  final String versionName;
  final String sheetId;
  final int templateVersion;

  const SheetQrPayload({
    required this.examId,
    required this.versionName,
    required this.sheetId,
    this.templateVersion = 1,
  });

  String get versionId => versionName.codeUnitAt(0) >= 65 &&
          versionName.codeUnitAt(0) <= 90
      ? '${versionName.codeUnitAt(0) - 65}'
      : '';

  Map<String, Object> _unsigned() => {
        'exam_id': examId,
        'version_id': versionId,
        'version_name': versionName,
        'sheet_id': sheetId,
        'template_version': templateVersion,
      };

  String encode() {
    final data = _unsigned();
    data['checksum'] = _checksum(jsonEncode(data));
    return jsonEncode(data);
  }

  static String newSheetId() {
    final random = Random.secure();
    return List.generate(8, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }

  static SheetQrPayload? decode(String raw) {
    try {
      if (raw.startsWith('EXM|')) {
        final fields = raw.split('|'); // Legacy sheets remain readable.
        if (fields.length != 3 || fields[1].isEmpty || fields[2].length != 1) return null;
        return SheetQrPayload(
          examId: fields[1],
          versionName: fields[2],
          sheetId: 'legacy-${fields[1]}-${fields[2]}',
        );
      }
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final examId = json['exam_id'];
      final versionName = json['version_name'];
      final sheetId = json['sheet_id'];
      final templateVersion = json['template_version'];
      final checksum = json['checksum'];
      if (examId is! String || examId.isEmpty ||
          versionName is! String || versionName.length != 1 ||
          sheetId is! String || sheetId.length != 16 ||
          templateVersion != 1 || checksum is! String) {
        return null;
      }
      final payload = SheetQrPayload(
        examId: examId,
        versionName: versionName,
        sheetId: sheetId,
        templateVersion: templateVersion as int,
      );
      if (json['version_id'] != payload.versionId) return null;
      final unsigned = Map<String, dynamic>.from(json)..remove('checksum');
      if (checksum != _checksum(jsonEncode(unsigned))) return null;
      return payload;
    } catch (_) {
      return null;
    }
  }

  static String _checksum(String value) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(value)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
