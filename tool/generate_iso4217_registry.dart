import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const String _generatorVersion = '1.0.0';

const String _listOneUrl =
    'https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-one.xml';
const String _listTwoUrl =
    'https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-two.doc';
const String _listThreeUrl =
    'https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-three.xml';

const Set<String> _preciousMetalCodes = {'XAU', 'XAG', 'XPT', 'XPD'};

const Set<String> _specialPurposeCodes = {
  'XTS',
  'XXX',
  'XDR',
  'XUA',
  'XSU',
  'XBA',
  'XBB',
  'XBC',
  'XBD',
};

const Set<String> _historicFundOrSpecialCodes = {
  'BEC',
  'BEL',
  'CHC',
  'ECV',
  'ESA',
  'ESB',
  'LUC',
  'LUL',
  'USS',
  'XEU',
  'XFO',
  'XFU',
  'XRE',
  'ZAL',
};

/// Legacy/pre-1993/redenomination SIX List Three codes without a single supported
/// numeric ISO 4217 minor-unit exponent (e.g. unassigned/`.` or multi-exponent).
const Set<String> _unsupportedHistoricalMinorUnitCodes = {
  'ALK',
  'ARY',
  'BGJ',
  'BGK',
  'BUK',
  'CSJ',
  'DDM',
  'GNE',
  'GNS',
  'GQE',
  'GWE',
  'ILP',
  'LAJ',
  'LSM',
  'MLF',
  'MTP',
  'MVQ',
  'MXP',
  'PEH',
  'PEI',
  'ROK',
  'SDP',
  'SUR',
  'UGS',
  'UGW',
  'UYP',
  'VNC',
};

const Set<int> _supportedMinorUnits = {0, 2, 3};

/// Exhaustive, verified minor-unit exponents for withdrawn currencies in SIX List Three.
///
/// SIX `list-three.xml` omits `<CcyMnrUnts>`, so the generator fails closed with a
/// [StateError] if any List Three code is absent from this map and not explicitly
/// excluded. Exponent `2` is never assumed implicitly.
const Map<String, int> _verifiedHistoricalMinorUnits = {
  // Exponent 0 (19 codes)
  'ADP': 0,
  'AOK': 0,
  'AON': 0,
  'AOR': 0,
  'BEF': 0,
  'BYB': 0,
  'BYR': 0,
  'ECS': 0,
  'ESP': 0,
  'GEK': 0,
  'GRD': 0,
  'ITL': 0,
  'LUF': 0,
  'MGF': 0,
  'PTE': 0,
  'ROL': 0,
  'TJR': 0,
  'TPE': 0,
  'TRL': 0,
  // Exponent 3 (1 code)
  'YDD': 3,
  // Exponent 2 (68 codes)
  'AFA': 2,
  'ANG': 2,
  'ARA': 2,
  'ARP': 2,
  'ATS': 2,
  'AYM': 2,
  'AZM': 2,
  'BAD': 2,
  'BGL': 2,
  'BGN': 2,
  'BOP': 2,
  'BRB': 2,
  'BRC': 2,
  'BRE': 2,
  'BRN': 2,
  'BRR': 2,
  'CSD': 2,
  'CSK': 2,
  'CUC': 2,
  'CYP': 2,
  'DEM': 2,
  'EEK': 2,
  'FIM': 2,
  'FRF': 2,
  'GHC': 2,
  'GHP': 2,
  'GWP': 2,
  'HRD': 2,
  'HRK': 2,
  'IEP': 2,
  'ILR': 2,
  'ISJ': 2,
  'LTL': 2,
  'LTT': 2,
  'LVL': 2,
  'LVR': 2,
  'MRO': 2,
  'MTL': 2,
  'MZE': 2,
  'MZM': 2,
  'NIC': 2,
  'NLG': 2,
  'PES': 2,
  'PLZ': 2,
  'RHD': 2,
  'RUR': 2,
  'SDD': 2,
  'SIT': 2,
  'SKK': 2,
  'SLL': 2,
  'SRG': 2,
  'STD': 2,
  'TMM': 2,
  'UAK': 2,
  'UYN': 2,
  'VEB': 2,
  'VEF': 2,
  'YUD': 2,
  'YUM': 2,
  'YUN': 2,
  'ZMK': 2,
  'ZRN': 2,
  'ZRZ': 2,
  'ZWC': 2,
  'ZWD': 2,
  'ZWL': 2,
  'ZWN': 2,
  'ZWR': 2,
};

class _ParsedCurrency {
  const _ParsedCurrency({
    required this.code,
    required this.numericCode,
    required this.name,
    required this.minorUnitExponent,
    this.withdrawalDate,
  });

  final String code;
  final String? numericCode;
  final String name;
  final int minorUnitExponent;
  final String? withdrawalDate;
}

Future<void> main() async {
  final client = HttpClient();
  try {
    stdout.writeln('Downloading official SIX Group ISO 4217 lists...');
    final listOneBytes = await _downloadBytes(client, _listOneUrl);
    final listTwoBytes = await _downloadBytes(client, _listTwoUrl);
    final listThreeBytes = await _downloadBytes(client, _listThreeUrl);

    final retrievalTimestamp = DateTime.now().toUtc().toIso8601String();
    final listOneSha256 = sha256.convert(listOneBytes).toString();
    final listTwoSha256 = sha256.convert(listTwoBytes).toString();
    final listThreeSha256 = sha256.convert(listThreeBytes).toString();

    stdout.writeln('  List One (XML):   ${listOneBytes.length} bytes');
    stdout.writeln('  List Two (DOC):   ${listTwoBytes.length} bytes');
    stdout.writeln('  List Three (XML): ${listThreeBytes.length} bytes');

    final listTwoFundCodes = _parseListTwoFunds(listTwoBytes);
    stdout.writeln(
      'Extracted ${listTwoFundCodes.length} registered fund codes from List Two DOC: '
      '${(listTwoFundCodes.toList()..sort()).join(', ')}',
    );

    final listOneXml = utf8.decode(listOneBytes);
    final listThreeXml = utf8.decode(listThreeBytes);

    final listOnePublishedDate = _extractPublishedDate(listOneXml, 'List One');
    final listThreePublishedDate = _extractPublishedDate(
      listThreeXml,
      'List Three',
    );

    final activeCurrencies = <String, _ParsedCurrency>{};
    final excludedReasons = <String, String>{};

    _parseListOne(
      listOneXml: listOneXml,
      listTwoFundCodes: listTwoFundCodes,
      activeCurrencies: activeCurrencies,
      excludedReasons: excludedReasons,
    );

    final historicalCurrencies = <String, _ParsedCurrency>{};
    _parseListThree(
      listThreeXml: listThreeXml,
      activeCurrencies: activeCurrencies,
      excludedReasons: excludedReasons,
      historicalCurrencies: historicalCurrencies,
    );

    final sortedActiveKeys = activeCurrencies.keys.toList()..sort();
    final sortedHistoricalKeys = historicalCurrencies.keys.toList()..sort();
    final sortedExcludedKeys = excludedReasons.keys.toList()..sort();

    final manifestFile = File('lib/domain/transaction/iso4217_manifest.dart');
    final registryDataFile = File(
      'lib/domain/transaction/iso4217_registry_data.dart',
    );

    manifestFile.writeAsStringSync(
      _renderManifest(
        retrievalTimestamp: retrievalTimestamp,
        listOnePublishedDate: listOnePublishedDate,
        listThreePublishedDate: listThreePublishedDate,
        listOneSha256: listOneSha256,
        listTwoSha256: listTwoSha256,
        listThreeSha256: listThreeSha256,
      ),
    );

    registryDataFile.writeAsStringSync(
      _renderRegistryData(
        activeCurrencies: activeCurrencies,
        sortedActiveKeys: sortedActiveKeys,
        historicalCurrencies: historicalCurrencies,
        sortedHistoricalKeys: sortedHistoricalKeys,
        excludedReasons: excludedReasons,
        sortedExcludedKeys: sortedExcludedKeys,
      ),
    );

    final formatResult = await Process.run(Platform.resolvedExecutable, [
      'format',
      manifestFile.path,
      registryDataFile.path,
    ]);
    if (formatResult.exitCode != 0) {
      throw StateError(
        'Failed to format generated ISO 4217 files:\n'
        '${formatResult.stdout}\n${formatResult.stderr}',
      );
    }

    stdout.writeln(
      'Generated ${manifestFile.path} and ${registryDataFile.path}',
    );
    stdout.writeln(
      'Summary: ${sortedActiveKeys.length} active, '
      '${sortedHistoricalKeys.length} historical, '
      '${sortedExcludedKeys.length} excluded.',
    );

    final bgn = historicalCurrencies['BGN'];
    if (bgn == null || bgn.minorUnitExponent != 2) {
      throw StateError(
        'Expected BGN in historical currencies with exponent 2, found: $bgn',
      );
    }
    stdout.writeln(
      'Verified BGN historical entry: exponent=${bgn.minorUnitExponent}, '
      'withdrawalDate=${bgn.withdrawalDate}',
    );
  } finally {
    client.close(force: true);
  }
}

Future<List<int>> _downloadBytes(HttpClient client, String url) async {
  final request = await client.getUrl(Uri.parse(url));
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException(
      'Failed to download $url (HTTP ${response.statusCode})',
      uri: Uri.parse(url),
    );
  }
  final builder = BytesBuilder(copy: false);
  await for (final chunk in response) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}

String _extractPublishedDate(String xml, String label) {
  final match = RegExp(r'<ISO_4217[^>]*Pblshd="([^"]+)"').firstMatch(xml);
  if (match == null) {
    throw StateError('Could not find Pblshd attribute in $label XML.');
  }
  return match.group(1)!;
}

Set<String> _parseListTwoFunds(List<int> listTwoBytes) {
  final raw = latin1.decode(listTwoBytes);
  const startMarker =
      'List two: Fund codes registered with the Maintenance Agency';
  const endMarker = 'Definitions of the fund types listed above';

  final startIdx = raw.indexOf(startMarker);
  final endIdx = raw.indexOf(endMarker);
  if (startIdx < 0 || endIdx <= startIdx) {
    throw StateError(
      'Could not locate List Two fund table markers in list-two.doc.',
    );
  }

  final tableSlice = raw.substring(startIdx, endIdx);
  final codePattern = RegExp(r'^[A-Z]{3}$');
  final cells = tableSlice.split(RegExp(r'[\x07\r\n]+'));
  final funds = <String>{};
  for (final cell in cells) {
    final trimmed = cell.trim();
    if (codePattern.hasMatch(trimmed)) {
      funds.add(trimmed);
    }
  }
  if (funds.isEmpty) {
    throw StateError('Extracted zero fund codes from list-two.doc.');
  }
  return funds;
}

void _parseListOne({
  required String listOneXml,
  required Set<String> listTwoFundCodes,
  required Map<String, _ParsedCurrency> activeCurrencies,
  required Map<String, String> excludedReasons,
}) {
  final entryPattern = RegExp(r'<CcyNtry>([\s\S]*?)</CcyNtry>');
  final codePattern = RegExp(r'<Ccy>([A-Z]{3})</Ccy>');
  final numericPattern = RegExp(r'<CcyNbr>([^<]+)</CcyNbr>');
  final minorUnitPattern = RegExp(r'<CcyMnrUnts>([^<]+)</CcyMnrUnts>');
  final countryPattern = RegExp(r'<CtryNm>([\s\S]*?)</CtryNm>');
  final namePattern = RegExp(r'<CcyNm([^>]*)>([\s\S]*?)</CcyNm>');
  final isFundAttrPattern = RegExp(r'IsFund="(true|WAHR)"');

  for (final match in entryPattern.allMatches(listOneXml)) {
    final body = match.group(1)!;
    final codeMatch = codePattern.firstMatch(body);
    if (codeMatch == null) {
      // Regions with no universal currency (e.g. Antarctica).
      continue;
    }

    final code = codeMatch.group(1)!;
    final countryName = _normalizeXmlText(
      countryPattern.firstMatch(body)?.group(1) ?? '',
    );
    final nameMatch = namePattern.firstMatch(body);
    final nameAttrs = nameMatch?.group(1) ?? '';
    final name = _normalizeXmlText(nameMatch?.group(2) ?? code);
    final numericCode = _normalizeXmlText(
      numericPattern.firstMatch(body)?.group(1) ?? '',
    );
    final minorUnitRaw = _normalizeXmlText(
      minorUnitPattern.firstMatch(body)?.group(1) ?? '',
    );

    if (listTwoFundCodes.contains(code) ||
        isFundAttrPattern.hasMatch(nameAttrs)) {
      excludedReasons[code] = 'registeredFund';
      activeCurrencies.remove(code);
      continue;
    }

    if (_preciousMetalCodes.contains(code)) {
      excludedReasons[code] = 'preciousMetal';
      activeCurrencies.remove(code);
      continue;
    }

    if (_specialPurposeCodes.contains(code) || countryName.startsWith('ZZ')) {
      excludedReasons[code] = 'specialPurpose';
      activeCurrencies.remove(code);
      continue;
    }

    final parsedExponent = int.tryParse(minorUnitRaw);
    if (parsedExponent == null ||
        !_supportedMinorUnits.contains(parsedExponent)) {
      excludedReasons[code] = 'unsupportedMinorUnit';
      activeCurrencies.remove(code);
      continue;
    }

    final existing = activeCurrencies[code];
    if (existing != null) {
      if (existing.minorUnitExponent != parsedExponent) {
        throw StateError(
          'Inconsistent minor-unit exponent for $code: '
          '${existing.minorUnitExponent} vs $parsedExponent',
        );
      }
      continue;
    }

    activeCurrencies[code] = _ParsedCurrency(
      code: code,
      numericCode: numericCode.isEmpty ? null : numericCode,
      name: name,
      minorUnitExponent: parsedExponent,
    );
  }
}

void _parseListThree({
  required String listThreeXml,
  required Map<String, _ParsedCurrency> activeCurrencies,
  required Map<String, String> excludedReasons,
  required Map<String, _ParsedCurrency> historicalCurrencies,
}) {
  final entryPattern = RegExp(r'<HstrcCcyNtry>([\s\S]*?)</HstrcCcyNtry>');
  final codePattern = RegExp(r'<Ccy>([A-Z]{3})</Ccy>');
  final numericPattern = RegExp(r'<CcyNbr>([^<]+)</CcyNbr>');
  final withdrawalPattern = RegExp(r'<WthdrwlDt>([^<]+)</WthdrwlDt>');
  final countryPattern = RegExp(r'<CtryNm>([\s\S]*?)</CtryNm>');
  final namePattern = RegExp(r'<CcyNm([^>]*)>([\s\S]*?)</CcyNm>');
  final isFundAttrPattern = RegExp(r'IsFund="(true|WAHR)"');

  final candidateHistoricExclusions = <String>{};
  final candidateUnsupportedMinorUnits = <String>{};

  for (final match in entryPattern.allMatches(listThreeXml)) {
    final body = match.group(1)!;
    final codeMatch = codePattern.firstMatch(body);
    if (codeMatch == null) {
      continue;
    }

    final code = codeMatch.group(1)!;
    // Active List One membership always takes precedence over historical List Three entries.
    if (activeCurrencies.containsKey(code) ||
        excludedReasons.containsKey(code)) {
      continue;
    }

    final countryName = _normalizeXmlText(
      countryPattern.firstMatch(body)?.group(1) ?? '',
    );
    final nameMatch = namePattern.firstMatch(body);
    final nameAttrs = nameMatch?.group(1) ?? '';
    final name = _normalizeXmlText(nameMatch?.group(2) ?? code);
    final numericCode = _normalizeXmlText(
      numericPattern.firstMatch(body)?.group(1) ?? '',
    );
    final withdrawalDate = _normalizeXmlText(
      withdrawalPattern.firstMatch(body)?.group(1) ?? '',
    );

    if (_historicFundOrSpecialCodes.contains(code) ||
        isFundAttrPattern.hasMatch(nameAttrs) ||
        countryName.startsWith('ZZ')) {
      candidateHistoricExclusions.add(code);
      continue;
    }

    if (_unsupportedHistoricalMinorUnitCodes.contains(code)) {
      candidateUnsupportedMinorUnits.add(code);
      continue;
    }

    final exponent = _verifiedHistoricalMinorUnits[code];
    if (exponent == null) {
      throw StateError(
        'Unclassified historical ISO 4217 code "$code" in SIX List Three. '
        'Add a verified minor-unit exponent or explicit exclusion.',
      );
    }

    final existing = historicalCurrencies[code];
    if (existing == null ||
        (existing.withdrawalDate ?? '').compareTo(withdrawalDate) < 0) {
      historicalCurrencies[code] = _ParsedCurrency(
        code: code,
        numericCode: numericCode.isEmpty ? null : numericCode,
        name: name,
        minorUnitExponent: exponent,
        withdrawalDate: withdrawalDate.isEmpty ? null : withdrawalDate,
      );
    }
  }

  for (final code in candidateHistoricExclusions) {
    if (!historicalCurrencies.containsKey(code) &&
        !activeCurrencies.containsKey(code) &&
        !excludedReasons.containsKey(code)) {
      excludedReasons[code] = 'historicFundOrSpecial';
    }
  }

  for (final code in candidateUnsupportedMinorUnits) {
    if (!historicalCurrencies.containsKey(code) &&
        !activeCurrencies.containsKey(code) &&
        !excludedReasons.containsKey(code)) {
      excludedReasons[code] = 'unsupportedMinorUnit';
    }
  }
}

String _normalizeXmlText(String raw) {
  return raw
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('\u00A0', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _escapeDartString(String value) {
  return value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$');
}

String _renderManifest({
  required String retrievalTimestamp,
  required String listOnePublishedDate,
  required String listThreePublishedDate,
  required String listOneSha256,
  required String listTwoSha256,
  required String listThreeSha256,
}) {
  return '''// GENERATED CODE - DO NOT MODIFY BY HAND.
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
  retrievalTimestamp: '$retrievalTimestamp',
  generatorVersion: '$_generatorVersion',
  listOnePublishedDate: '$listOnePublishedDate',
  listThreePublishedDate: '$listThreePublishedDate',
  listOneUrl:
      '$_listOneUrl',
  listOneSha256:
      '$listOneSha256',
  listTwoUrl:
      '$_listTwoUrl',
  listTwoSha256:
      '$listTwoSha256',
  listThreeUrl:
      '$_listThreeUrl',
  listThreeSha256:
      '$listThreeSha256',
);
''';
}

String _renderRegistryData({
  required Map<String, _ParsedCurrency> activeCurrencies,
  required List<String> sortedActiveKeys,
  required Map<String, _ParsedCurrency> historicalCurrencies,
  required List<String> sortedHistoricalKeys,
  required Map<String, String> excludedReasons,
  required List<String> sortedExcludedKeys,
}) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Regenerate via: dart run tool/generate_iso4217_registry.dart')
    ..writeln()
    ..writeln("part of 'currency.dart';")
    ..writeln()
    ..writeln(
      'const Map<String, _CurrencyDefinition> _activeCurrencyDefinitions = {',
    );

  for (final code in sortedActiveKeys) {
    final c = activeCurrencies[code]!;
    final numericLiteral = c.numericCode == null
        ? 'null'
        : "'${_escapeDartString(c.numericCode!)}'";
    buffer.writeln(
      "  '$code': _CurrencyDefinition("
      "code: '$code', "
      'numericCode: $numericLiteral, '
      "name: '${_escapeDartString(c.name)}', "
      'minorUnitExponent: ${c.minorUnitExponent},'
      '),',
    );
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln(
      'const Map<String, _CurrencyDefinition> _historicalCurrencyDefinitions = {',
    );

  for (final code in sortedHistoricalKeys) {
    final c = historicalCurrencies[code]!;
    final numericLiteral = c.numericCode == null
        ? 'null'
        : "'${_escapeDartString(c.numericCode!)}'";
    final withdrawalLiteral = c.withdrawalDate == null
        ? 'null'
        : "'${_escapeDartString(c.withdrawalDate!)}'";
    buffer.writeln(
      "  '$code': _CurrencyDefinition("
      "code: '$code', "
      'numericCode: $numericLiteral, '
      "name: '${_escapeDartString(c.name)}', "
      'minorUnitExponent: ${c.minorUnitExponent}, '
      'withdrawalDate: $withdrawalLiteral,'
      '),',
    );
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln(
      'const Map<String, ExcludedCurrencyReason> _excludedCurrencyReasons = {',
    );

  for (final code in sortedExcludedKeys) {
    buffer.writeln(
      "  '$code': ExcludedCurrencyReason.${excludedReasons[code]},",
    );
  }
  buffer.writeln('};');

  return buffer.toString();
}
