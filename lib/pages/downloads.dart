import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lame/flutter_lame.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'pixel_art.dart';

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
  String status = '';
  SendPort? _cancel;
  bool _cancelled = false;
  bool _closed = false;

  void _update(String message) {
    status = message;
    if (!_closed) notifyListeners();
  }

  void cancel() {
    _cancelled = true;
    _cancel?.send(null);
    _update('Cancelling…');
  }

  Future<void> start() async {
    if (running) return;
    final id = youtubeId(link.text);
    if (id == null) return _update('Paste a valid YouTube video link.');
    running = true;
    _cancelled = false;
    _update('Preparing…');
    final updates = ReceivePort();
    updates.listen((event) {
      if (event is SendPort) {
        _cancel = event;
        if (_cancelled) event.send(null);
      } else if (!_cancelled && event is String) {
        _update(event);
      }
    });
    try {
      if (await _channel.invokeMethod<bool>('prepare') != true) {
        status = 'Allow storage access to save music.';
        return;
      }
      final cache = await getTemporaryDirectory();
      final token = RootIsolateToken.instance!;
      final port = updates.sendPort;
      status = await Isolate.run(() => _convert(id, cache.path, token, port));
    } catch (_) {
      status = 'Could not start conversion. Try again.';
    } finally {
      updates.close();
      running = false;
      _cancel = null;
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

Future<String> _convert(
  String id,
  String cache,
  RootIsolateToken token,
  SendPort updates,
) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  final yt = YoutubeExplode();
  final stop = ReceivePort();
  var cancelled = false;
  stop.listen((_) {
    cancelled = true;
    yt.close();
  });
  updates.send(stop.sendPort);
  final directory = Directory('$cache/pixie-conversion');
  const timeout = Duration(seconds: 25);
  var failure =
      'Video unavailable. Check your connection or try another public video.';
  try {
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create();
    updates.send('Finding audio…');
    final video = await yt.videos.get(id).timeout(timeout);
    final streams = yt.videos.streamsClient;
    final manifest = await streams.getManifest(id).timeout(timeout);
    final formats = manifest.audioOnly.where(
      (s) =>
          s.container == StreamContainer.mp4 ||
          s.container == StreamContainer.webM,
    );
    final aac = formats.where((s) => s.container == StreamContainer.mp4);
    final audio = (aac.isEmpty ? formats : aac).withHighestBitrate();
    final input = File('${directory.path}/audio.${audio.container.name}');
    final output = File('${directory.path}/output.mp3');
    final file = await input.open(mode: FileMode.write);
    try {
      var received = 0;
      var last = -1;
      await for (final chunk in streams.get(audio).timeout(timeout)) {
        if (cancelled) return 'Cancelled';
        await file.writeFrom(chunk);
        received += chunk.length;
        final percent = received * 100 ~/ audio.size.totalBytes;
        if (percent != last) updates.send('Downloading  $percent%');
        last = percent;
      }
      if (received != audio.size.totalBytes) {
        return 'Incomplete download. Try again.';
      }
    } finally {
      await file.close();
    }
    if (cancelled) return 'Cancelled';
    failure = 'Could not encode this audio. Try another video.';
    updates.send('Converting to MP3…');
    await _encode(input, output, () => cancelled);
    if (cancelled) return 'Cancelled';
    failure = 'Could not save the MP3. Check storage space.';
    updates.send('Saving…');
    final name = await _channel.invokeMethod<String>('publish', {
      'path': output.path,
      'title': video.title,
    });
    return 'Saved to Music/Pixie/$name';
  } catch (error) {
    if (cancelled) return 'Cancelled';
    if (error is FileSystemException) return 'Check available storage space.';
    return failure;
  } finally {
    stop.close();
    yt.close();
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Retry cleanup when the next conversion starts.
    }
  }
}

Future<void> _encode(File input, File output, bool Function() cancelled) async {
  final file = await output.open(mode: FileMode.write);
  LameMp3Encoder? encoder;
  try {
    await _channel.invokeMethod<void>('decode', input.path);
    while (!cancelled()) {
      final chunk = (await _channel.invokeMapMethod<String, dynamic>('pcm'))!;
      final bytes = chunk['data'] as Uint8List;
      if (bytes.isEmpty) break;
      final channels = chunk['channels'] as int;
      encoder ??= LameMp3Encoder(
        sampleRate: chunk['rate'] as int,
        numChannels: channels,
      );
      final samples = ByteData.sublistView(bytes);
      final left = Int16List(bytes.length ~/ (channels * 2));
      final right = channels == 2 ? Int16List(left.length) : null;
      for (var i = 0; i < left.length; i++) {
        final offset = i * channels * 2;
        left[i] = samples.getInt16(offset, Endian.little);
        if (right != null) {
          right[i] = samples.getInt16(offset + 2, Endian.little);
        }
      }
      await file.writeFrom(
        await encoder.encode(leftChannel: left, rightChannel: right),
      );
    }
    if (cancelled()) return;
    if (encoder == null) throw StateError('Empty audio');
    await file.writeFrom(await encoder.flush());
  } finally {
    await file.close();
    await _channel.invokeMethod<void>('finish');
    await encoder?.close();
  }
}

class Downloads extends StatelessWidget {
  const Downloads(this.job, {super.key});
  final Conversion job;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: job,
    builder: (context, _) => ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const PixelIcon('download', size: 40, color: rose),
        const SizedBox(height: 20),
        const Text(
          'YouTube to MP3',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: job.link,
          enabled: !job.running,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'YouTube video link',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: job.running ? job.cancel : job.start,
          child: Text(job.running ? 'Cancel' : 'Convert to MP3'),
        ),
        if (job.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(job.status, semanticsLabel: job.status),
          ),
        const SizedBox(height: 12),
        const Text(
          '128 kbps • Music/Pixie\nUse videos you own or have permission to download. Keep Pixie open during conversion.',
          style: TextStyle(color: lavender, height: 1.6, fontSize: 12),
        ),
      ],
    ),
  );
}
