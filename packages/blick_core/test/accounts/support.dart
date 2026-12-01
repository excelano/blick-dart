// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

String fakeIdToken(Map<String, Object?> claims) =>
    'h.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.s';
