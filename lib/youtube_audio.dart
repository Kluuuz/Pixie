import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class AudioTransferDenied implements Exception {}

class AudioRateLimited implements Exception {}

class AudioInterrupted implements Exception {}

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
  final _stop = Completer<void>();
  bool get _closed => _stop.isCompleted;

  void close() {
    if (_closed) return;
    _stop.complete();
    _metadata.close();
    _media.close(force: true);
  }

  // The generic manifest checks a video rendition first. Only request audio
  // URLs supplied directly for this playable video.
  Future<({String title, List<AudioSource> sources, int? seconds})> resolve(
    String id,
  ) async {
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
    return (
      title: data['videoDetails']['title'] as String,
      sources: sources,
      seconds: int.tryParse('${data['videoDetails']['lengthSeconds']}'),
    );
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
    void Function(int) progress, {
    void Function()? onRetry,
  }) async {
    for (final source in sources.take(3)) {
      if (_closed) break;
      final file = File('${folder.path}/audio.${source.extension}');
      final output = await file.open(mode: FileMode.write);
      var complete = false;
      try {
        complete = await _transfer(source, output, progress, onRetry);
        if (complete) return file;
      } finally {
        await output.close();
        if (!complete) await file.delete();
      }
    }
    throw const FormatException('Audio unavailable');
  }

  // Stream a single response under disk backpressure. Resume only when the
  // server supplied a strong validator for the exact same representation.
  Future<bool> _transfer(
    AudioSource source,
    RandomAccessFile output,
    void Function(int) progress,
    void Function()? onRetry,
  ) async {
    var received = 0;
    var last = -1;
    String? validator;
    for (var attempt = 0; attempt < 3 && !_closed; attempt++) {
      if (attempt > 0) {
        onRetry?.call();
        last = -1;
        await Future.any([
          _stop.future,
          Future<void>.delayed(Duration(milliseconds: 400 * attempt)),
        ]);
        if (_closed) break;
      }
      try {
        final request = await _media.getUrl(source.url).timeout(_timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        if (received > 0 && validator != null) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-');
          request.headers.set(HttpHeaders.ifRangeHeader, validator);
        }
        final response = await request.close().timeout(_timeout);
        final status = response.statusCode;
        final tag = response.headers.value(HttpHeaders.etagHeader);
        final partial =
            status == 206 &&
            received > 0 &&
            validator != null &&
            (tag == null || tag == validator) &&
            response.headers.value(HttpHeaders.contentRangeHeader) ==
                'bytes $received-${source.length - 1}/${source.length}';
        if ((status != 200 && !partial) ||
            response.headers.contentType?.primaryType == 'text') {
          await response.listen(null).cancel();
          if (status == 401 || status == 403) throw AudioTransferDenied();
          if (status == 429) throw AudioRateLimited();
          if (status == 408 ||
              status == 502 ||
              status == 503 ||
              status == 504) {
            throw AudioInterrupted();
          }
          if (received == 0 && status == 404) return false;
          throw const FormatException('Invalid audio response');
        }
        if (!partial) {
          if (received > 0) {
            await output.truncate(0);
            await output.setPosition(0);
            received = 0;
          }
          validator = tag != null && tag.startsWith('"') ? tag : null;
        }
        await for (final chunk in response.timeout(_timeout)) {
          if (_closed) return false;
          if (received + chunk.length > source.length) {
            throw const FormatException('Invalid audio size');
          }
          await output.writeFrom(chunk);
          received += chunk.length;
          final percent = received * 100 ~/ source.length;
          if (percent != last) progress(percent);
          last = percent;
        }
        if (received == source.length && !_closed) return true;
        throw AudioInterrupted();
      } catch (error) {
        if (_closed) break;
        if (error is! SocketException &&
            error is! TimeoutException &&
            error is! HttpException &&
            error is! AudioInterrupted) {
          rethrow;
        }
        if (attempt == 2 || received == source.length) rethrow;
      }
    }
    return false;
  }
}
