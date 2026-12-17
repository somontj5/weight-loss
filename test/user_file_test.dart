import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:weightloss/data/repositories/data_export_service.dart';
import 'package:weightloss/services/ai/key_store.dart';
import 'package:weightloss/data/media_store.dart';
import 'helpers.dart';

void main() {
  test('старый файл с app=FITTY загружается', () async {
    final f = File('/home/user/uploaded_files/fitty-export-2026-12-15.json.txt');
    if (!f.existsSync()) return;
    final env = Env(DateTime(2026, 12, 15));
    final root = await Directory.systemTemp.createTemp('fitty_u_');
    final r = await DataExportService(env.db, MediaStore(root: () async => root))
        .importFromFile(f.path);
    expect(r.rows, greaterThan(100));
    expect(r.skippedRows, 0);
  });

  test('ключи AQ. и AIza разбираются', () {
    final k = KeyStore.parse('AQ.Ab8RN6Jxyz1234567890abcdefghijkl-_x, "AIzaSyA1234567890abcdefghijklmnopqrstu".');
    expect(k.length, 2);
    expect(k.first.startsWith('AQ.'), isTrue);
    expect(k.last.endsWith('.'), isFalse);
  });
}
