// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// Every delegated scope Blick asks for at sign-in and on refresh.
const List<String> graphScopes = [
  'User.Read',
  'Mail.ReadWrite',
  'Mail.Send',
  'Calendars.ReadWrite',
  'MailboxSettings.ReadWrite',
  'Chat.ReadWrite',
  'Chat.Create',
  'Presence.ReadWrite',
  'offline_access',
  'openid',
  'profile',
];

/// The Entra app registration Blick signs in with: the published one, or
/// one the user supplies.
final class Registration {
  const Registration({required this.clientId, required this.tenant});

  /// A registration from user-entered fields; an empty field takes the
  /// published value.
  factory Registration.custom({String clientId = '', String tenant = ''}) {
    final id = clientId.trim(), tenantId = tenant.trim();
    return Registration(
      clientId: id.isEmpty ? published.clientId : id,
      tenant: tenantId.isEmpty ? published.tenant : tenantId,
    );
  }

  static const published = Registration(
    clientId: '0ce3820d-db53-4b2e-9621-6c4ccc086d5a',
    tenant: 'organizations',
  );

  final String clientId;
  final String tenant;

  bool get isPublished =>
      clientId == published.clientId && tenant == published.tenant;

  Uri get authorizeUrl => _endpoint('authorize');

  Uri get tokenUrl => _endpoint('token');

  Uri _endpoint(String name) =>
      Uri.https('login.microsoftonline.com', '/$tenant/oauth2/v2.0/$name');
}
