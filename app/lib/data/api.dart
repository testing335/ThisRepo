import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/domain.dart';

class PncApi {
  final SupabaseClient client;
  final String baseUrl, publishableKey;
  PncApi(this.client, {required this.baseUrl, required this.publishableKey});
  Future<dynamic> read(String action, [Json data = const {}]) => client
      .rpc<dynamic>('pnc_read', params: {'p_action': action, 'p_data': data})
      .timeout(const Duration(seconds: 20));
  Future<dynamic> command(String action, Json data, {String? requestId}) async {
    final id = requestId ?? newId();
    for (var attempt = 0; ; attempt++) {
      try {
        return await client
            .rpc<dynamic>(
              'pnc_mutate',
              params: {'p_action': action, 'p_data': data, 'p_request_id': id},
            )
            .timeout(const Duration(seconds: 20));
      } on http.ClientException {
        if (attempt >= 1) rethrow;
      } on TimeoutException {
        if (attempt >= 1) rethrow;
      }
    }
  }

  Future<Json> edge(String function, Json data) async {
    final response = await client.functions
        .invoke(function, body: data)
        .timeout(const Duration(seconds: 75));
    final result = object(response.data);
    if (result['error'] != null)
      throw Exception(object(result['error'])['message']);
    return result;
  }

  Future<Uint8List> downloadEvidence(Uri uri) async {
    if (uri.scheme != 'https' ||
        uri.host != Uri.parse(baseUrl).host ||
        !uri.path.startsWith('/storage/v1/'))
      throw const FormatException('Invalid evidence download.');
    final transport = http.Client();
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await transport
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200)
        throw const FormatException(
          'Reopen the file to renew its private link.',
        );
      final buffer = BytesBuilder();
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        buffer.add(chunk);
        if (buffer.length > 10 * 1024 * 1024)
          throw const FormatException('The file exceeds 10 MB.');
      }
      return buffer.takeBytes();
    } finally {
      transport.close();
    }
  }

  Future<Json> upload(
    Uint8List bytes,
    String mime,
    String entityType,
    String entityId,
    String category, {
    required bool consent,
  }) async {
    if (!consent) {
      throw const FormatException(
        'Accept the verification consent before uploading evidence.',
      );
    }
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024)
      throw const FormatException('Choose a non-empty file up to 10 MB.');
    final session = client.auth.currentSession;
    if (session == null) throw const FormatException('Sign in again.');
    final boundary = 'pnc-${newId()}', buffer = BytesBuilder();
    void add(String value) => buffer.add(utf8.encode(value));
    for (final entry in {
      'entity_type': entityType,
      'entity_id': entityId,
      'category': category,
      'consent': consent ? 'true' : 'false',
    }.entries) {
      add(
        '--$boundary\r\nContent-Disposition: form-data; name="${entry.key}"\r\n\r\n${entry.value}\r\n',
      );
    }
    add(
      '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="evidence"\r\nContent-Type: $mime\r\n\r\n',
    );
    buffer.add(bytes);
    add('\r\n--$boundary--\r\n');
    final transport = http.Client();
    try {
      final request = http.Request(
        'POST',
        Uri.parse('$baseUrl/functions/v1/files'),
      )..followRedirects = false;
      request.headers.addAll({
        'Authorization': 'Bearer ${session.accessToken}',
        'apikey': publishableKey,
        'Content-Type': 'multipart/form-data; boundary=$boundary',
      });
      request.bodyBytes = buffer.takeBytes();
      final response = await transport
          .send(request)
          .timeout(const Duration(seconds: 60));
      final source = await response.stream.bytesToString().timeout(
        const Duration(seconds: 30),
      );
      final result = object(jsonDecode(source));
      if (response.statusCode >= 400)
        throw Exception(
          object(result['error'])['message'] ??
              'The file could not be uploaded.',
        );
      return result;
    } finally {
      transport.close();
    }
  }
}
