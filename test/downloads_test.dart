import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prototype/pages/downloads.dart';
import 'package:prototype/youtube_audio.dart';

void main() {
  test(
    'lookup shows elapsed time and distinguishes fallback from transfer',
    () {
      expect(lookupStatus(-1, Duration.zero), 'Finding audio… 0s');
      expect(lookupStatus(-1, const Duration(seconds: 8)), 'Finding audio… 8s');
      expect(
        lookupStatus(-3, const Duration(seconds: 31)),
        'Trying another audio source… 31s',
      );
      expect(lookupStatus(0, const Duration(seconds: 32)), 'Downloading 0%');
    },
  );

  testWidgets('offline and storage errors permit another submission', (
    tester,
  ) async {
    const channel = MethodChannel('pixie/mp3');
    final messenger = tester.binding.defaultBinaryMessenger;
    final job = Conversion();
    addTearDown(job.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    job.edit('https://youtu.be/TESTPROBE01');
    const messages = {
      'no_network': 'You are offline',
      'offline': 'Connection lost',
      'storage': 'storage space',
    };
    for (final code in messages.keys) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: code);
      });
      await job.start();
      expect(job.status, contains(messages[code]));
      expect(job.link.text, 'https://youtu.be/TESTPROBE01');
      expect(job.running, isFalse);
      expect(job.saving, isFalse);
    }
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    await job.start();
    expect(job.status, 'Allow storage access to save music.');
    expect(job.running, isFalse);
  });

  testWidgets(
    'cancel while preparing prevents a second submission or transfer',
    (tester) async {
      const channel = MethodChannel('pixie/mp3');
      final messenger = tester.binding.defaultBinaryMessenger;
      final prepared = Completer<bool>();
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) {
        calls.add(call.method);
        return prepared.future;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final job = Conversion();
      addTearDown(job.dispose);
      job.edit('https://youtu.be/TESTPROBE01');
      final result = job.start();
      await job.start();
      job.cancel();
      prepared.complete(true);
      await result;
      expect(calls, ['prepare']);
      expect(job.status, 'Cancelled');
      expect(job.running, isFalse);
      expect(job.saving, isFalse);
    },
  );

  test('reads PCM from unaligned channel data and reuses aligned input', () {
    final packet = Uint8List.fromList([0, 1, 0, 254, 255]);
    expect(pcmSamples(Uint8List.sublistView(packet, 1)), [1, -2]);
    final aligned = Uint8List.fromList([0, 128, 255, 127]);
    final samples = pcmSamples(aligned);
    expect(samples, [-32768, 32767]);
    aligned[0] = 1;
    expect(samples.first, -32767);
  });

  test('budget includes both temporary files and the final copy', () {
    const reserve = 4 * 1024 * 1024;
    expect(conversionSpace(2000000, 60), 2960000 + reserve);
    expect(conversionSpace(100000, 60), 1920000 + reserve);
    expect(conversionSpace(100000, null), 200000 + reserve);
  });

  group('audio transfer', () {
    late HttpServer server;
    late Directory folder;
    late YoutubeAudio client;
    late List<int> progress;
    late int requests;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.defaultResponseHeaders.contentType = ContentType('audio', 'mp4');
      folder = await Directory.systemTemp.createTemp('pixie-test-');
      client = HttpOverrides.runWithHttpOverrides(
        YoutubeAudio.new,
        _LocalHttp(),
      );
      progress = [];
      requests = 0;
    });

    tearDown(() async {
      client.close();
      await server.close(force: true);
      await folder.delete(recursive: true);
    });

    Future<File> download(int length) => client.download(
      [
        AudioSource(
          Uri.http('127.0.0.1:${server.port}', '/audio'),
          length,
          'm4a',
          128000,
        ),
      ],
      folder,
      progress.add,
    );

    test(
      'streams a long response once with bounded progress updates',
      () async {
        final block = List<int>.generate(65536, (i) => i % 256);
        server.listen((req) async {
          requests++;
          expect(req.headers.value('range'), isNull);
          for (var i = 0; i < 96; i++) {
            req.response.add(block);
            await req.response.flush();
          }
          await req.response.close();
        });
        final file = await download(block.length * 96);
        expect(await file.length(), block.length * 96);
        expect(progress.last, 100);
        expect(progress, progress.toSet().toList()..sort());
        expect(progress.length, lessThanOrEqualTo(101));
        expect(requests, 1);
      },
    );

    test('resumes a short response at the validated offset', () async {
      server.listen((req) async {
        final response = req.response;
        response.headers.set('etag', '"sample"');
        if (++requests == 1) {
          response.add([1, 2]);
        } else {
          expect(req.headers.value('range'), 'bytes=2-');
          expect(req.headers.value('if-range'), '"sample"');
          response.statusCode = 206;
          response.headers.set('content-range', 'bytes 2-4/5');
          response.add([3, 4, 5]);
        }
        await response.close();
      });
      expect(await (await download(5)).readAsBytes(), [1, 2, 3, 4, 5]);
      expect(requests, 2);
    });

    test(
      'uses bounded Android ranges and resumes an interrupted range',
      () async {
        server.listen((req) async {
          final response = req.response;
          response.headers.set('etag', '"sample"');
          if (++requests == 1) {
            expect(req.headers.value('range'), 'bytes=0-4');
            response.statusCode = 206;
            response.headers.set('content-range', 'bytes 0-4/5');
            response.add([1, 2]);
          } else {
            expect(req.headers.value('range'), 'bytes=2-4');
            expect(req.headers.value('if-range'), '"sample"');
            response.statusCode = 206;
            response.headers.set('content-range', 'bytes 2-4/5');
            response.add([3, 4, 5]);
          }
          await response.close();
        });
        final file = await client.download(
          [
            AudioSource(
              Uri.http('127.0.0.1:${server.port}', '/audio', {'c': 'ANDROID'}),
              5,
              'm4a',
              128000,
            ),
          ],
          folder,
          progress.add,
        );
        expect(await file.readAsBytes(), [1, 2, 3, 4, 5]);
        expect(requests, 2);
      },
    );

    test('splits large Android transfers into bounded ranges', () async {
      const firstLength = 10379935;
      const totalLength = firstLength + 2;
      server.listen((req) async {
        final response = req.response;
        response.statusCode = 206;
        response.headers.set('etag', '"sample"');
        if (++requests == 1) {
          expect(req.headers.value('range'), 'bytes=0-${firstLength - 1}');
          response.headers.set(
            'content-range',
            'bytes 0-${firstLength - 1}/$totalLength',
          );
          final block = List<int>.filled(65536, 7);
          var remaining = firstLength;
          while (remaining > 0) {
            final size = remaining < block.length ? remaining : block.length;
            response.add(block.sublist(0, size));
            remaining -= size;
          }
        } else {
          expect(
            req.headers.value('range'),
            'bytes=$firstLength-${totalLength - 1}',
          );
          expect(req.headers.value('if-range'), '"sample"');
          response.headers.set(
            'content-range',
            'bytes $firstLength-${totalLength - 1}/$totalLength',
          );
          response.add([8, 9]);
        }
        await response.close();
      });
      final file = await client.download(
        [
          AudioSource(
            Uri.http('127.0.0.1:${server.port}', '/audio', {'c': 'ANDROID'}),
            totalLength,
            'm4a',
            128000,
          ),
        ],
        folder,
        progress.add,
      );
      expect(await file.length(), totalLength);
      expect((await file.openRead(0, 1).first).single, 7);
      expect(requests, 2);
    });

    test('restarts cleanly when the representation changes', () async {
      server.listen((req) async {
        final first = ++requests == 1;
        req.response.headers.set('etag', first ? '"old"' : '"new"');
        req.response.add(first ? [7, 8] : [1, 2, 3]);
        await req.response.close();
      });
      expect(await (await download(3)).readAsBytes(), [1, 2, 3]);
      expect(requests, 2);
    });

    for (final code in [401, 403, 429]) {
      test('Android source HTTP $code with another rendition', () async {
        server.listen((req) async {
          requests++;
          if (req.uri.path == '/first') {
            req.response.statusCode = code;
          } else {
            req.response.add([4, 5, 6]);
          }
          await req.response.close();
        });
        AudioSource source(String path) => AudioSource(
          Uri.http('127.0.0.1:${server.port}', path, {'c': 'ANDROID'}),
          3,
          path == '/first' ? 'm4a' : 'webm',
          128000,
        );
        final first = source('/first');
        final result = client.download(
          [first, first, source('/second')],
          folder,
          progress.add,
        );
        if (code == 403) {
          final file = await result;
          expect(await file.readAsBytes(), [4, 5, 6]);
          expect(progress.last, 100);
          expect(requests, 2);
          expect(await folder.list().length, 1);
        } else {
          await expectLater(
            result,
            throwsA(
              code == 401
                  ? isA<AudioTransferDenied>()
                  : isA<AudioRateLimited>(),
            ),
          );
          expect(requests, 1);
          expect(await folder.list().isEmpty, isTrue);
        }
      });
    }

    for (final code in [403, 429, 503]) {
      test('handles HTTP $code and removes partial data', () async {
        server.listen((req) async {
          if (++requests == 1) {
            req.response.add([1, 2]);
          } else {
            req.response.statusCode = code;
          }
          await req.response.close();
        });
        final expected = switch (code) {
          403 => isA<AudioTransferDenied>(),
          429 => isA<AudioRateLimited>(),
          _ => isA<AudioInterrupted>(),
        };
        await expectLater(download(5), throwsA(expected));
        expect(requests, code == 503 ? 3 : 2);
        expect(await folder.list().isEmpty, isTrue);
      });
    }

    test('rejects a mismatched resume offset', () async {
      server.listen((req) async {
        req.response.headers.set('etag', '"sample"');
        if (++requests > 1) {
          req.response.statusCode = 206;
          req.response.headers.set('content-range', 'bytes 0-1/4');
        }
        req.response.add([1, 2]);
        await req.response.close();
      });
      await expectLater(download(4), throwsFormatException);
      expect(await folder.list().isEmpty, isTrue);
    });

    test('cancelling a stalled body releases the partial file', () async {
      final started = Completer<void>();
      server.listen((req) async {
        requests++;
        req.response.add([1]);
        await req.response.flush();
        started.complete();
      });
      final pending = expectLater(download(6), throwsA(anything));
      await started.future;
      client.close();
      await pending.timeout(const Duration(seconds: 3));
      expect(requests, 1);
      expect(await folder.list().isEmpty, isTrue);
    });
  });

  test('accepts video links only from supported YouTube hosts', () {
    const id = 'HOfdboHvshg';
    for (final link in [
      'https://youtu.be/$id?si=test',
      'https://music.youtube.com/watch?v=$id&list=test',
      'https://www.youtube.com/watch?v=$id&list=RD$id&start_radio=1',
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

// Keep loopback tests independent of host proxies and Flutter's HTTP stub.
class _LocalHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = (_) => 'DIRECT';
}
