// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../auth/pkce.dart';
import '../auth/registration.dart';
import 'id_token.dart';

/// A signed-in Microsoft 365 account, identified by the ID token's tenant
/// and object id rather than by its address or registration.
final class Account {
  const Account({
    required this.id,
    required this.registration,
    required this.tenantId,
    required this.objectId,
    required this.address,
    required this.name,
  });

  factory Account.fromJson(Map<String, Object?> json) => Account(
    id: json['id'] as String,
    registration: Registration(
      clientId: json['clientId'] as String,
      tenant: json['tenant'] as String,
    ),
    tenantId: json['tenantId'] as String,
    objectId: json['objectId'] as String,
    address: json['address'] as String,
    name: json['name'] as String,
  );

  static String newId() => randomUrlSafe(12);

  final String id;
  final Registration registration;
  final String tenantId;
  final String objectId;
  final String address;
  final String name;

  bool isIdentity(IdTokenClaims claims) =>
      claims.tenantId == tenantId && claims.objectId == objectId;

  Map<String, Object?> toJson() => {
    'id': id,
    'clientId': registration.clientId,
    'tenant': registration.tenant,
    'tenantId': tenantId,
    'objectId': objectId,
    'address': address,
    'name': name,
  };
}

/// The address domain without its last label, lowercased; the full address
/// when another account in [all] shares that short name.
String accountShortName(Account account, Iterable<Account> all) {
  final short = _shortName(account.address);
  final taken = all.any(
    (other) => other.id != account.id && _shortName(other.address) == short,
  );
  return taken ? account.address : short;
}

String _shortName(String address) {
  final labels = address.split('@').last.toLowerCase().split('.');
  return (labels.length > 1 ? labels.take(labels.length - 1) : labels).join(
    '.',
  );
}
