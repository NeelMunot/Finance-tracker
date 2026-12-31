// GENERATED CODE - DO NOT MODIFY BY HAND.
// Regenerate via: dart run tool/generate_iso4217_registry.dart

/// Provenance metadata for the bundled offline SIX Group ISO 4217 currency registry.
class Iso4217Manifest {
  const Iso4217Manifest({
    required this.retrievalTimestamp,
    required this.generatorVersion,
    required this.listOnePublishedDate,
    required this.listThreePublishedDate,
    required this.listOneUrl,
    required this.listOneSha256,
    required this.listTwoUrl,
    required this.listTwoSha256,
    required this.listThreeUrl,
    required this.listThreeSha256,
  });

  /// Actual UTC ISO-8601 timestamp when source files were downloaded.
  final String retrievalTimestamp;

  /// Version of `tool/generate_iso4217_registry.dart`.
  final String generatorVersion;

  /// `Pblshd` attribute reported in SIX List One XML.
  final String listOnePublishedDate;

  /// `Pblshd` attribute reported in SIX List Three XML.
  final String listThreePublishedDate;

  /// Official SIX List One (current currencies and funds) XML URL.
  final String listOneUrl;

  /// Complete 64-character lowercase hex SHA-256 of the downloaded List One bytes.
  final String listOneSha256;

  /// Official SIX List Two (registered fund codes) DOC URL.
  final String listTwoUrl;

  /// Complete 64-character lowercase hex SHA-256 of the downloaded List Two bytes.
  final String listTwoSha256;

  /// Official SIX List Three (historic denominations) XML URL.
  final String listThreeUrl;

  /// Complete 64-character lowercase hex SHA-256 of the downloaded List Three bytes.
  final String listThreeSha256;
}

/// Active provenance manifest computed from actual SIX Group downloaded source bytes.
const Iso4217Manifest currentIso4217Manifest = Iso4217Manifest(
  retrievalTimestamp: '2026-12-31T11:43:24.447657Z',
  generatorVersion: '1.0.0',
  listOnePublishedDate: '2026-09-17',
  listThreePublishedDate: '2026-01-01',
  listOneUrl: 'https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-one.xml',
  listOneSha256:
      '33139b438657d1cee116ba737807ea71d19d6de4b90f799a09c56f0cc6a1b0ff',
  listTwoUrl: 'https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-two.doc',
  listTwoSha256:
      '2c59a66ec930fd72332b7aebb6f5d940205497ca4ab39c6d34a076af2d70468c',
  listThreeUrl: 'https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-three.xml',
  listThreeSha256:
      '98fde2423cdb916dd59dcf5fe96222edad8fa198d865c1c83dbc464b9cc52387',
);
