import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class AudioTransferDenied implements Exception {}

class AudioSource {
  const AudioSource(this.url, this.length, this.extension, this.bitrate);
  final Uri url;
  final int length;
  final String extension;
  final int bitrate;
}

class YoutubeAudio {
  final _metadata = YoutubeHttpClient();
  final _media = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  static const _timeout = Duration(seconds: 25);
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _metadata.close();
    _media.close(force: true);
  }

  // The generic manifest checks a video rendition first. Only request audio
  // URLs supplied directly for this playable video.
  Future<({String title, List<AudioSource> sources})> resolve(String id) async {
    final client = YoutubeApiClient.androidSdkless;
    final body = await _metadata
        .postString(
          client.apiUrl,
          body: {...client.payload, 'videoId': id},
          headers: {
            ...client.headers,
            'Content-Type': 'application/json',
            'User-Agent': client.payload['context']['client']['userAgent'],
          },
        )
        .timeout(_timeout);
    final data = jsonDecode(body);
    if (data['playabilityStatus']?['status'] != 'OK' ||
        data['videoDetails']?['videoId'] != id) {
      throw const FormatException('Unavailable video');
    }
    final sources = parseFormats(
      data['streamingData']?['adaptiveFormats'] ?? [],
    );
    if (sources.isEmpty) throw const FormatException('No audio');
    return (title: data['videoDetails']['title'] as String, sources: sources);
  }

  static List<AudioSource> parseFormats(List<dynamic> formats) {
    final sources = <AudioSource>[];
    for (final format in formats) {
      final mime = format['mimeType']?.toString().split(';').first;
      if (mime != 'audio/mp4' && mime != 'audio/webm') continue;
      if (format['audioTrack']?['audioIsDefault'] == false) continue;
      final url = Uri.tryParse(format['url'] ?? '');
      final length = int.tryParse('${format['contentLength']}');
      if (url == null ||
          url.scheme != 'https' ||
          !url.host.endsWith('.googlevideo.com') ||
          length == null ||
          length <= 0) {
        continue;
      }
      sources.add(
        AudioSource(
          url,
          length,
          mime == 'audio/mp4' ? 'm4a' : 'webm',
          format['bitrate'] ?? 0,
        ),
      );
    }
    sources.sort((a, b) {
      if (a.extension != b.extension) return a.extension == 'm4a' ? -1 : 1;
      return (a.bitrate - 128000).abs().compareTo((b.bitrate - 128000).abs());
    });
    return sources;
  }

  Future<File> download(
    List<AudioSource> sources,
    Directory folder,
    void Function(int) progress,
  ) async {
    for (final source in sources.take(3)) {
      if (_closed) break;
      final file = File('${folder.path}/audio.${source.extension}');
      final output = await file.open(mode: FileMode.write);
      try {
        var received = 0;
        var last = -1;
        while (received < source.length && !_closed) {
          final end = (received + 256 * 1024 - 1).clamp(0, source.length - 1);
          final request = await _media.getUrl(source.url).timeout(_timeout);
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-$end');
          final response = await request.close().timeout(_timeout);
          final range = response.headers.value(HttpHeaders.contentRangeHeader);
          final partial =
              response.statusCode == 206 &&
              range == 'bytes $received-$end/${source.length}';
          final full = response.statusCode == 200 && received == 0;
          if ((!partial && !full) ||
              response.headers.contentType?.primaryType == 'text') {
            await response.listen(null).cancel();
            if (response.statusCode == 403 && received > 0) {
              throw AudioTransferDenied();
            }
            if (received > 0 || response.statusCode == 429) {
              throw const FormatException('Audio transfer interrupted');
            }
            break;
          }
          final expected = full ? source.length : end + 1;
          await for (final chunk in response.timeout(_timeout)) {
            received += chunk.length;
            if (received > expected) {
              throw const FormatException('Invalid audio size');
            }
            await output.writeFrom(chunk);
            final percent = received * 100 ~/ source.length;
            if (percent != last) progress(percent);
            last = percent;
          }
          if (received != expected) break;
        }
        if (received == source.length) return file;
      } finally {
        await output.close();
      }
      await file.delete();
    }
    throw const FormatException('Audio unavailable');
  }
}
