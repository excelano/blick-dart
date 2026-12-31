// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_localizations.dart';

/// What the composer says when sending fails with [error]; the raw text only
/// for a failure it does not recognize.
String sendFailureText(AppLocalizations l10n, Object error) => switch (error) {
  SocketException() ||
  http.ClientException() ||
  TimeoutException() => l10n.composeErrorOffline,
  GraphError(status: 429 || 503) => l10n.composeErrorBusy,
  GraphError(status: 507) ||
  GraphError(code: 'ErrorQuotaExceeded') => l10n.composeErrorMailboxFull,
  GraphError(status: 403) => l10n.composeErrorNotAllowed,
  _ => l10n.composeErrorSendFailed('$error'),
};
