import 'package:flutter_test/flutter_test.dart';
import 'package:prototype/pages/downloads.dart';
import 'package:prototype/youtube_audio.dart';

void main() {
  test('accepts video links only from supported YouTube hosts', () {
    const id = 'HOfdboHvshg';
    for (final link in [
      'https://youtu.be/$id?si=test',
      'https://music.youtube.com/watch?v=$id&list=test',
      'https://youtube.com/shorts/$id',
    ]) {
      expect(youtubeId(link), id);
    }
    expect(youtubeId('https://youtube.com.example.org/watch?v=$id'), isNull);
    expect(youtubeId('https://youtube.com/watch?v=short'), isNull);
  });

  test('video renditions and unusable sources cannot hide valid audio', () {
    const audio = {
      'url': 'https://media.googlevideo.com/audio',
      'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
      'contentLength': '846744',
      'bitrate': 130492,
    };
    final results = YoutubeAudio.parseFormats([
      {...audio, 'mimeType': 'video/webm'},
      {...audio, 'url': 'https://googlevideo.com.example.org/audio'},
      {...audio, 'contentLength': '0'},
      {...audio, 'url': null},
      {...audio, 'bitrate': 48000},
      audio,
    ]);
    expect(results.map((s) => s.bitrate), [130492, 48000]);
    expect(results.first.extension, 'm4a');
  });
}
