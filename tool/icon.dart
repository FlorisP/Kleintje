import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:kleintje/fox.dart';

void main() {
  test('Export Kleintje iconen', () async {
    for (final directory in [
      'web',
      'android/app/src/main/res',
      'ios/Runner/Assets.xcassets/AppIcon.appiconset',
    ]) {
      for (final file in Directory(
        directory,
      ).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.png')) continue;
        final content = file.readAsBytesSync();
        final dim = content.buffer.asByteData().getUint32(16);
        final recorder = PictureRecorder();
        final c = Canvas(recorder);
        c.drawColor(const Color(0xffffe2bf), BlendMode.src);
        c.scale(dim / 180);
        c.translate(15, 22);
        const Fox().paint(c, const Size(150, 130));
        final img = await recorder.endRecording().toImage(dim, dim);
        final bytes = await img.toByteData(format: ImageByteFormat.png);
        file.writeAsBytesSync(bytes!.buffer.asUint8List());
        img.dispose();
      }
    }
  });
}
