import 'package:flutter_test/flutter_test.dart';
import 'package:smart_language/layout_mapper.dart';

void main() {
  group('LayoutMapper', () {
    test('converts the main English-layout example to Arabic', () {
      expect(
        LayoutMapper.englishToArabic('hgsghl ugd;l'),
        'السلام عليكم',
      );
    });

    test('converts the main Arabic text back to physical English keys', () {
      expect(
        LayoutMapper.arabicToEnglish('السلام عليكم'),
        'hgsghl ugd;l',
      );
    });

    test('autoFix detects Arabic versus Latin script', () {
      expect(LayoutMapper.autoFix('hgsghl'), 'السلام');
      expect(LayoutMapper.autoFix('السلام'), 'hgsghl');
    });
  });
}
