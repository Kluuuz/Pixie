import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lame/flutter_lame.dart';
import 'package:path_provider/path_provider.dart';

import 'pixel_art.dart';
import 'type.dart';

const _channel = MethodChannel('pixie/mp3');

String? youtubeId(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || !['https', 'http'].contains(uri.scheme)) return null;
  final parts = uri.pathSegments;
  String? id;
  if (uri.host == 'youtu.be' && parts.length == 1) {
    id = parts.first;
  } else if (const {
    'youtube.com',
    'www.youtube.com',
    'music.youtube.com',
    'm.youtube.com',
  }.contains(uri.host)) {
    if (uri.path == '/watch') id = uri.queryParameters['v'];
    if (parts.length == 2 &&
        const {'shorts', 'embed', 'live'}.contains(parts.first)) {
      id = parts.last;
    }
  }
  return id != null && RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id) ? id : null;
}

class Conversion extends ChangeNotifier {
  final link = TextEditingController();
  bool running = false;
  String? title;
  int? percent;
  bool saving = false;
  void edit(String value) {
    if (running) return;
    link.text = value;
    title = null;
    percent = null;
    _update('');
  }

  String status = '';
  SendPort? _cancel;
  final _scrollPulse = Stopwatch();
  bool _cancelled = false;
  bool _closed = false;

  void onScroll(ScrollNotification event) {
    if (!running || _cancel == null || saving || _cancelled) return;
    if (event is ScrollEndNotification) {
      _scrollPulse.stop();
      _cancel!.send(false);
    } else if (event is ScrollUpdateNotification &&
        (!_scrollPulse.isRunning || _scrollPulse.elapsedMilliseconds >= 120)) {
      _scrollPulse
        ..reset()
        ..start();
      _cancel!.send(true);
    }
  }

  void _update(String message) {
    status = message;
    if (!_closed) notifyListeners();
  }

  void cancel() {
    if (!running || saving || _cancelled) return;
    _cancelled = true;
    _cancel?.send(null);
    _update('Cancelling…');
  }

  Future<void> start() async {
    if (running) return;
    final id = youtubeId(link.text);
    if (id == null) return _update('Paste a valid YouTube video link.');
    title = null;
    percent = null;
    running = true;
    _cancelled = false;
    _update('Preparing…');
    final updates = ReceivePort();
    final progressClock = Stopwatch()..start();
    updates.listen((event) {
      if (event is (SendPort,)) {
        // Decide on the UI isolate so an accepted cancel always wins.
        saving = !_cancelled && !_closed;
        event.$1.send(saving);
        if (saving) {
          percent = null;
          _update('Saving…');
        }
      } else if (event is SendPort) {
        _cancel = event;
        if (_cancelled) event.send(null);
      } else if (!_cancelled && event is (String, int)) {
        // Fast transfers can emit every percentage before a single UI frame.
        if (percent != null &&
            event.$2 < 99 &&
            progressClock.elapsedMilliseconds < 125) {
          return;
        }
        progressClock.reset();
        percent = event.$2;
        _update('${event.$1}  ${event.$2}%');
      } else if (!_cancelled && event is (String,)) {
        title = event.$1;
        _update('Downloading…');
      } else if (!_cancelled && event is String) {
        percent = null;
        _update(event);
      }
    });
    try {
      final allowed = await _channel.invokeMethod<bool>('prepare');
      if (_cancelled) {
        status = 'Cancelled';
        return;
      }
      if (allowed != true) {
        status = 'Allow storage access to save music.';
        return;
      }
      final cache = await getTemporaryDirectory();
      if (_cancelled) {
        status = 'Cancelled';
        return;
      }
      status = await _runConversion(id, cache.path, updates.sendPort);
    } catch (error, stack) {
      debugPrint('Pixie conversion startup: ${error.runtimeType}\n$stack');
      status = _cancelled
          ? 'Cancelled'
          : _transferError(error) ?? 'Could not start conversion. Try again.';
    } finally {
      updates.close();
      saving = false;
      running = false;
      _cancel = null;
      _scrollPulse.stop();
      if (!_closed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _closed = true;
    if (running) cancel();
    link.dispose();
    super.dispose();
  }
}

String? _transferError(Object error) {
  if (error is PlatformException && error.code == 'no_network') {
    return 'You are offline. Connect to the internet and try again.';
  }
  if (error is SocketException ||
      error is TimeoutException ||
      error is HttpException ||
      error is PlatformException && error.code == 'offline') {
    return 'Connection lost. Check your internet and try again.';
  }
  if (error is FileSystemException ||
      error is PlatformException && error.code == 'storage') {
    return 'Check available storage space.';
  }
  return null;
}

// Keep the isolate closure separate from the listener and its ReceivePort.
Future<String> _runConversion(String id, String cache, SendPort updates) {
  final token = RootIsolateToken.instance!;
  return Isolate.run(() => _convert(id, cache, token, updates));
}

Future<String> _convert(
  String id,
  String cache,
  RootIsolateToken token,
  SendPort updates,
) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  Timer? monitor;
  final stop = ReceivePort();
  var cancelled = false;
  // A short lease prevents a disposed list or tab switch stranding the job.
  final scroll = Stopwatch();
  stop.listen((event) {
    if (event is bool) {
      if (event) {
        scroll
          ..reset()
          ..start();
      } else {
        scroll.stop();
      }
      return;
    }
    cancelled = true;
    if (monitor != null) {
      unawaited(
        _channel.invokeMethod<void>('cancelYoutube').catchError((_) {}),
      );
    }
  });
  updates.send(stop.sendPort);
  final directory = Directory('$cache/pixie-conversion');

  var failure =
      'Video unavailable. Check your connection or try another public video.';
  try {
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create();
    if (cancelled) return 'Cancelled';
    updates.send('Preparing downloader…');
    final lookup = Stopwatch()..start();
    String? lastStatus;
    var polling = false;
    monitor = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      if (polling ||
          cancelled ||
          (scroll.isRunning && scroll.elapsedMilliseconds < 500)) {
        return;
      }
      polling = true;
      try {
        final p = await _channel.invokeMethod<int>('youtubeProgress');
        if (monitor != null && p != null && p != -2) {
          final status = lookupStatus(p, lookup.elapsed);
          if (status != lastStatus) {
            lastStatus = status;
            updates.send(p < 0 ? status : ('Downloading', p));
          }
        }
      } on PlatformException {
        // The transfer result is authoritative.
      } finally {
        polling = false;
      }
    });
    final video = await _channel.invokeMapMethod<String, dynamic>(
      'youtube',
      id,
    );
    monitor.cancel();
    monitor = null;
    if (cancelled) return 'Cancelled';
    final title = video!['title'] as String;
    updates.send((title,));
    final input = File(video['path'] as String);
    final seconds = video['seconds'] as int;
    final requiredBytes = conversionSpace(await input.length(), seconds);
    final available = await _channel.invokeMethod<int>('availableBytes');
    if (cancelled) return 'Cancelled';
    if (available != null && available < requiredBytes) {
      final mb = (requiredBytes + 1048575) ~/ 1048576;
      return 'Free up space. This conversion needs about $mb MB available.';
    }
    final output = File('${directory.path}/output.mp3');
    failure = 'Could not encode this audio. Try another video.';
    updates.send('Converting to MP3…');
    await _encode(input, output, () => cancelled, scroll, updates);
    if (cancelled) return 'Cancelled';
    failure = 'Could not save the MP3. Check storage space.';
    final approval = ReceivePort();
    updates.send((approval.sendPort,));
    final publish = await approval.first.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
    approval.close();
    if (cancelled || publish != true) return 'Cancelled';
    await input.delete();
    final name = await _channel.invokeMethod<String>('publish', {
      'path': output.path,
      'title': title,
    });
    return 'Saved to Music/Pixie/$name';
  } catch (error, stack) {
    if (cancelled) return 'Cancelled';
    if (error is PlatformException && error.code == 'lookup_timeout') {
      return 'Audio lookup timed out. Check your connection and try again.';
    }
    if (error is PlatformException && error.code == 'denied') {
      return 'YouTube denied this download. No MP3 was saved. Try again later.';
    }
    if (error is PlatformException && error.code == 'limited') {
      return 'Too many requests. Wait a while before trying again.';
    }
    debugPrint('Pixie conversion: ${error.runtimeType}\n$stack');
    return _transferError(error) ?? failure;
  } finally {
    stop.close();
    monitor?.cancel();
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Retry cleanup when the next conversion starts.
    }
  }
}

// Cache holds input + MP3 during encoding, then two MP3 copies while saving.
int conversionSpace(int inputBytes, int? seconds) {
  final encoded = seconds != null && seconds > 0 ? seconds * 16000 : inputBytes;
  return (inputBytes > encoded ? inputBytes : encoded) +
      encoded +
      4 * 1024 * 1024;
}

String lookupStatus(int progress, Duration elapsed) {
  if (progress >= 0) return 'Downloading $progress%';
  final stage = progress == -3
      ? 'Trying another audio source'
      : 'Finding audio';
  return '$stage… ${elapsed.inSeconds}s';
}

Future<void> _encode(
  File input,
  File output,
  bool Function() cancelled,
  Stopwatch scroll,
  SendPort updates,
) async {
  final file = await output.open(mode: FileMode.write);
  LameMp3Encoder? encoder;
  try {
    final durationUs = await _channel.invokeMethod<int>('decode', input.path);
    var frames = 0;
    var last = -1;
    while (!cancelled()) {
      // Yield between PCM chunks while a drag or fling needs the CPU.
      while (scroll.isRunning &&
          scroll.elapsedMilliseconds < 250 &&
          !cancelled()) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      if (cancelled()) return;
      final chunk = (await _channel.invokeMapMethod<String, dynamic>('pcm'))!;
      final bytes = chunk['data'] as Uint8List;
      if (bytes.isEmpty) break;
      final channels = chunk['channels'] as int;
      encoder ??= LameMp3Encoder(
        sampleRate: chunk['rate'] as int,
        numChannels: channels,
      );
      // Platform channels can place PCM at an odd offset inside the message.
      // Copy only unaligned chunks and keep aligned mono input zero-copy.
      final samples = pcmSamples(bytes);
      final left = channels == 1 ? samples : Int16List(samples.length ~/ 2);
      final right = channels == 2 ? Int16List(left.length) : null;
      if (right != null) {
        for (var i = 0; i < left.length; i++) {
          left[i] = samples[2 * i];
          right[i] = samples[2 * i + 1];
        }
      }
      await file.writeFrom(
        await encoder.encode(leftChannel: left, rightChannel: right),
      );
      frames += left.length;
      if (durationUs != null && durationUs > 0) {
        final rate = chunk['rate'] as int;
        final percent = (frames * 100000000 ~/ (durationUs * rate)).clamp(
          0,
          99,
        );
        if (percent != last) updates.send(('Converting to MP3', percent));
        last = percent;
      }
    }
    if (cancelled()) return;
    if (encoder == null) throw StateError('Empty audio');
    await file.writeFrom(await encoder.flush());
  } finally {
    await Future.wait<void>([
      file.close(),
      _channel.invokeMethod<void>('finish'),
      if (encoder != null) encoder.close(),
    ]);
  }
}

Int16List pcmSamples(Uint8List bytes) => Int16List.sublistView(
  bytes.offsetInBytes.isOdd ? Uint8List.fromList(bytes) : bytes,
);

class Downloads extends StatelessWidget {
  const Downloads(this.job, {super.key});
  final Conversion job;
  Future<void> _paste(BuildContext context) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted || job.running) return;
    final value = data?.text?.trim();
    if (value == null || value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copy a YouTube link first.')),
      );
      return;
    }
    job.edit(value);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: job,
    builder: (context, _) => ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        const Row(
          children: [
            PixelIcon('download', size: 26, color: rose),
            SizedBox(width: 12),
            Expanded(child: Text('YouTube to MP3', style: heading)),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const ShapeDecoration(
            color: Color(0xff300e57),
            shape: BeveledRectangleBorder(
              side: BorderSide(color: Color(0xff9675c9), width: 1.5),
              borderRadius: BorderRadius.all(Radius.circular(10)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Video link',
                style: TextStyle(fontSize: 18, color: lavender),
              ),
              const SizedBox(height: 10),
              Semantics(
                container: true,
                child: TextField(
                  controller: job.link,
                  onChanged: (_) {
                    if (job.status.isNotEmpty) {
                      job.title = null;
                      job._update('');
                    }
                  },
                  enabled: !job.running,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  style: const TextStyle(fontSize: 18, height: 1.25),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xff200b40),
                    hintText: 'Paste a YouTube link',
                    hintStyle: const TextStyle(color: lavender, fontSize: 17),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    border: const OutlineInputBorder(),
                    suffixIcon: ValueListenableBuilder(
                      valueListenable: job.link,
                      builder: (context, value, _) {
                        final empty = value.text.isEmpty;
                        return IconButton(
                          tooltip: empty ? 'Paste link' : 'Clear link',
                          onPressed: job.running
                              ? null
                              : () {
                                  if (empty) {
                                    _paste(context);
                                  } else {
                                    job.edit('');
                                  }
                                },
                          icon: Icon(
                            empty ? Icons.content_paste : Icons.close,
                            color: lavender,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text('MP3  /  128 kbps', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 8),
              const Text(
                'Save to Music/Pixie',
                style: TextStyle(fontSize: 17, color: lavender, height: 1.25),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: job.saving || job._cancelled && job.running
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        if (job.running) {
                          job.cancel();
                        } else {
                          job.start();
                        }
                      },
                child: Text(
                  job.saving
                      ? 'Saving…'
                      : job.running
                      ? 'Cancel'
                      : 'Convert to MP3',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
        if (job.title != null)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(
              job.title!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, height: 1.25),
            ),
          ),
        if (job.running)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: LinearProgressIndicator(
              minHeight: 7,
              color: rose,
              backgroundColor: plum,
              value: job.percent == null ? null : job.percent! / 100,
            ),
          ),
        if (job.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Semantics(
              liveRegion: !job.running,
              child: Text(
                job.status,
                style: const TextStyle(height: 1.25, fontSize: 18),
              ),
            ),
          ),
        if (job.running) ...[
          const SizedBox(height: 18),
          const Text(
            'Keep Pixie open. You can switch tabs.',
            style: TextStyle(color: lavender, height: 1.25, fontSize: 17),
          ),
        ],
      ],
    ),
  );
}
