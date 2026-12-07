import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/audio/just_audio_cue_player.dart';

/// T07 cue budget: the bundled cue is short, mono 16-bit PCM WAV, well under
/// the 250 ms limit (docs/AUDIO_INTEGRATION.md section 5).
void main() {
  test('bundled cue asset is a 120 ms mono PCM WAV below 250 ms', () {
    final bytes = File(JustAudioCuePlayer.asset).readAsBytesSync();
    final h = ByteData.sublistView(Uint8List.fromList(bytes));
    String tag(int o) => String.fromCharCodes(bytes.sublist(o, o + 4));
    expect(tag(0), 'RIFF');
    expect(tag(8), 'WAVE');
    expect(h.getUint16(20, Endian.little), 1, reason: 'PCM');
    expect(h.getUint16(22, Endian.little), 1, reason: 'mono');
    final rate = h.getUint32(24, Endian.little);
    final dataBytes = h.getUint32(40, Endian.little);
    final ms = dataBytes / 2 / rate * 1000;
    expect(ms, closeTo(120, 1));
    expect(ms, lessThan(250));
  });
}
