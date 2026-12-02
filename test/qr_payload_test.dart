import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:examenscanner/qr_payload.dart';

void main() {
  test('QR payload round trips with a unique sheet id and checksum', () {
    final payload = SheetQrPayload(
      examId: 'exam-12',
      versionName: 'B',
      sheetId: SheetQrPayload.newSheetId(),
    );

    final decoded = SheetQrPayload.decode(payload.encode());

    expect(decoded?.examId, 'exam-12');
    expect(decoded?.versionName, 'B');
    expect(decoded?.versionId, '1');
    expect(decoded?.sheetId, payload.sheetId);
    expect(SheetQrPayload.newSheetId(), isNot(payload.sheetId));
  });

  test('QR payload rejects tampering and unknown template versions', () {
    final payload = SheetQrPayload(
      examId: 'exam-12',
      versionName: 'A',
      sheetId: SheetQrPayload.newSheetId(),
    );
    final changed = jsonDecode(payload.encode()) as Map<String, dynamic>;
    changed['exam_id'] = 'exam-99';
    expect(SheetQrPayload.decode(jsonEncode(changed)), isNull);

    final unknown = jsonDecode(payload.encode()) as Map<String, dynamic>;
    unknown['template_version'] = 2;
    expect(SheetQrPayload.decode(jsonEncode(unknown)), isNull);
  });

  test('legacy QR remains readable', () {
    final decoded = SheetQrPayload.decode('EXM|abc|C');
    expect(decoded?.examId, 'abc');
    expect(decoded?.versionName, 'C');
    expect(SheetQrPayload.decode('EXM|abc'), isNull);
  });
}
