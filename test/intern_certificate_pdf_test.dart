import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/main.dart';

void main() {
  test('intern certificate PDF contains the saved intern details', () {
    final bytes = internCertificatePdfBytes(
      internName: 'Asha Example',
      domain: 'Flutter Development',
      college: 'Example College',
      registerNumber: 'REG-104',
      project: 'Mobile CRM',
      joiningDate: '2026-01-10',
      endDate: '2026-04-10',
      issueDate: '2026-04-12',
    );
    final pdf = latin1.decode(bytes);

    expect(pdf, startsWith('%PDF-1.4'));
    expect(pdf, contains('xref'));
    expect(pdf, contains('Asha Example'));
    expect(pdf, contains('Flutter Development'));
    expect(pdf, contains('REG-104'));
    expect(pdf, contains('2026-04-12'));
    expect(pdf, endsWith('%%EOF'));
  });
}
