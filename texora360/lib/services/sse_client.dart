import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_api.dart';
import 'auth_storage.dart';

/// One parsed Server-Sent Event: the `data:` payload (possibly multi-line,
/// joined with `\n` per the SSE spec) plus its `event:`/`id:` fields.
/// [event] defaults to `'message'` when the server omits an `event:` line,
/// matching the browser EventSource convention.
class SseEvent {
  final String event;
  final String data;
  final String? id;

  const SseEvent({required this.event, required this.data, this.id});
}

/// A hand-rolled SSE client on top of `package:http`'s streaming API,
/// rather than a browser `EventSource` (Dart has none) or a third-party
/// package — matches this codebase's existing "just use http" style (see
/// FetchApi). Authenticates the streaming GET with the same
/// `Authorization: Bearer <token>` header [FetchApi] attaches to ordinary
/// requests, re-read from [AuthStorage] on every (re)connect so a token
/// refreshed elsewhere is picked up automatically.
///
/// [connect] yields events forever, reconnecting with capped exponential
/// backoff on any drop or error, until [close] is called. One [SseClient]
/// instance is meant to back exactly one logical subscription for its
/// lifetime — construct a new one to reconnect to a different URI.
class SseClient {
  SseClient({http.Client? client, AuthApi? authApi})
    : _client = client ?? http.Client(),
      _authApi = authApi ?? AuthApi();

  final http.Client _client;
  final AuthApi _authApi;
  bool _closed = false;

  static const _initialBackoff = Duration(seconds: 1);
  static const _maxBackoff = Duration(seconds: 30);

  /// [onOpen] runs each time a connection is established — the first one and
  /// every reconnect after a drop — so a caller can re-fetch whatever it may
  /// have missed while it was disconnected (events are not replayed).
  Stream<SseEvent> connect(Uri uri, {void Function()? onOpen}) async* {
    var backoff = _initialBackoff;

    while (!_closed) {
      try {
        final token = await AuthStorage.accessToken;
        final request =
            http.Request('GET', uri)
              ..headers['Accept'] = 'text/event-stream'
              ..headers['Cache-Control'] = 'no-cache'
              ..headers.addAll(
                token != null ? {'Authorization': 'Bearer $token'} : const {},
              );

        final streamed = await _client.send(request);

        if (streamed.statusCode == 401) {
          await _authApi.refresh();
          throw http.ClientException(
            'SSE unauthorized (401) — token refreshed, will retry',
            uri,
          );
        }
        if (streamed.statusCode != 200) {
          throw http.ClientException(
            'SSE connect failed: HTTP ${streamed.statusCode}',
            uri,
          );
        }

        backoff = _initialBackoff; // reset once a connection succeeds
        onOpen?.call();

        String? eventName;
        String? eventId;
        final dataLines = <String>[];

        await for (final line in streamed.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          if (_closed) return;

          if (line.isEmpty) {
            if (dataLines.isNotEmpty) {
              yield SseEvent(
                event: eventName ?? 'message',
                data: dataLines.join('\n'),
                id: eventId,
              );
            }
            eventName = null;
            eventId = null;
            dataLines.clear();
            continue;
          }
          if (line.startsWith(':')) continue; // comment/heartbeat, ignored
          if (line.startsWith('event:')) {
            eventName = line.substring(6).trim();
          } else if (line.startsWith('id:')) {
            eventId = line.substring(3).trim();
          } else if (line.startsWith('data:')) {
            dataLines.add(line.substring(5).trim());
          }
        }
        // Stream ended (server closed it) — fall through to reconnect.
      } catch (_) {
        // Network error, non-200, or a forced-401 retry above — swallow and
        // reconnect below. There is no useful action for a caller to take
        // per-error here; connection state is instead observable through
        // whether events keep arriving.
      }

      if (_closed) return;
      await Future.delayed(backoff);
      final next = backoff * 2;
      backoff = next > _maxBackoff ? _maxBackoff : next;
    }
  }

  /// Stops reconnecting and ends the stream returned by [connect]. Safe to
  /// call once the owner (e.g. a provider's dispose) is done with this
  /// client; the underlying [http.Client] is closed too.
  void close() {
    _closed = true;
    _client.close();
  }
}
