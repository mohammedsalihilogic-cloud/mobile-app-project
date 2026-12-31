import 'package:flutter/foundation.dart';

enum VoiceNavigationAction {
  openEmployees,
  searchEmployees,
  addEmployee,
  openCustomers,
  searchCustomers,
  addCustomer,
  openAmc,
}

enum VoiceNavigationStatus { notNavigation, matched, unclear, denied }

void voiceNavigationDebugLog(String step) {
  if (kDebugMode) debugPrint('[VoiceNavigation] $step');
}

class VoiceNavigationIntent {
  final VoiceNavigationAction action;
  final String understoodCommand;
  final String destination;
  final Map<String, String> formFields;
  final String? searchQuery;
  final String language;

  const VoiceNavigationIntent({
    required this.action,
    required this.understoodCommand,
    required this.destination,
    this.formFields = const {},
    this.searchQuery,
    this.language = 'en',
  });
}

class VoiceNavigationMatch {
  final VoiceNavigationStatus status;
  final VoiceNavigationIntent? intent;
  final List<String> options;

  const VoiceNavigationMatch({
    required this.status,
    this.intent,
    this.options = const [],
  });
}

class VoiceNavigationMatcher {
  static const supportedCommands = [
    'Open employees',
    'Search employees for [name]',
    'Add employee name [name], phone [number]',
    'Show customers',
    'Search customers for [name]',
    'Add customer name [name], phone [number]',
    'Open AMC',
  ];
  static const _tanglishCommands = [
    'employee list pannu',
    'employee thedu pannu',
    'employee add pannu',
    'customer list pannu',
    'customer thedu pannu',
    'customer add pannu',
    'AMC open pannu',
  ];

  static const _employeeWords = {'employee', 'employees'};
  static const _customerWords = {'customer', 'customers', 'client', 'clients'};
  static const _amcWords = {'amc'};
  static const _addWords = {'add', 'create', 'new'};
  static const _openWords = {'open', 'show', 'view', 'list', 'go', 'navigate'};
  static const _searchWords = {'search', 'find', 'lookup'};
  static const _nameWords = {'name', 'named'};
  static const _phoneWords = {'phone', 'mobile', 'number'};
  static const _otherActionWords = {
    'page',
    'form',
    'screen',
    'alerts',
    'delete',
    'remove',
    'edit',
    'update',
  };
  static const _fillerWords = {
    'a',
    'an',
    'ah',
    'the',
    'my',
    'me',
    'please',
    'to',
    'i',
    'want',
    'can',
    'you',
    'pannu',
    'pannunga',
    'oda',
    'venum',
    'for',
    'with',
    'and',
  };
  static const _tamilAliases = {
    'பணியாளர்களை': 'employees',
    'பணியாளர்கள்': 'employees',
    'பணியாளரை': 'employee',
    'பணியாளர்': 'employee',
    'ஊழியர்களை': 'employees',
    'ஊழியர்கள்': 'employees',
    'ஊழியரை': 'employee',
    'ஊழியர்': 'employee',
    'வாடிக்கையாளர்களை': 'customers',
    'வாடிக்கையாளர்கள்': 'customers',
    'வாடிக்கையாளரை': 'customer',
    'வாடிக்கையாளர்': 'customer',
    'திறக்கவும்': 'open',
    'திறக்க': 'open',
    'திறந்து': 'open',
    'திற': 'open',
    'காட்டுங்கள்': 'show',
    'காட்டவும்': 'show',
    'காட்டுங்க': 'show',
    'காட்டு': 'show',
    'காண்பி': 'show',
    'பார்க்கவும்': 'view',
    'பாருங்கள்': 'view',
    'பார்க்க': 'view',
    'பார்': 'view',
    'பட்டியலை': 'list',
    'பட்டியல்': 'list',
    'சேர்க்கவும்': 'add',
    'சேர்க்க': 'add',
    'சேர்': 'add',
    'தேடுங்கள்': 'search',
    'தேடவும்': 'search',
    'தேடு': 'search',
    'பக்கம்': 'page',
    'எனக்கு': 'me',
    'தயவுசெய்து': 'please',
  };
  static const _tanglishAliases = {
    'thirakkavum': 'open',
    'thiranga': 'open',
    'thira': 'open',
    'kaattunga': 'show',
    'kaatunga': 'show',
    'kattunga': 'show',
    'kaatu': 'show',
    'kaami': 'show',
    'paarunga': 'view',
    'paarkka': 'view',
    'paaka': 'view',
    'paaru': 'view',
    'seerkka': 'add',
    'serunga': 'add',
    'seru': 'add',
    'thedunga': 'search',
    'thedu': 'search',
    'enakku': 'me',
    'please': 'please',
  };

  static bool isAllowed({required bool isStaff, required bool isAdmin}) =>
      isStaff || isAdmin;

  static VoiceNavigationMatch match(
    String command, {
    required bool isStaff,
    required bool isAdmin,
    String language = 'en',
  }) {
    final rawCommand = command;
    var normalizedCommand = command.toLowerCase();
    final tamilAliases = _tamilAliases.entries.toList()
      ..sort((left, right) => right.key.length.compareTo(left.key.length));
    for (final alias in tamilAliases) {
      normalizedCommand = normalizedCommand.replaceAll(
        alias.key,
        ' ${alias.value} ',
      );
    }
    final tanglishAliases = _tanglishAliases.entries.toList()
      ..sort((left, right) => right.key.length.compareTo(left.key.length));
    for (final alias in tanglishAliases) {
      normalizedCommand = normalizedCommand.replaceAll(
        RegExp('\\b${RegExp.escape(alias.key)}\\b'),
        ' ${alias.value} ',
      );
    }
    final normalizedWords = RegExp(
      r'[a-z0-9]+|[\u0B80-\u0BFF]+',
    ).allMatches(normalizedCommand).map((match) => match[0]!).toList();
    if (normalizedWords.isEmpty) {
      return const VoiceNavigationMatch(
        status: VoiceNavigationStatus.notNavigation,
      );
    }

    final searchCommand = normalizedWords.any(_searchWords.contains);
    final commandHead = normalizedCommand
        .split(RegExp(r'\b(?:name|named|phone|mobile)\b'))
        .first;
    final hasAddFieldsCue = RegExp(
      r'\b(?:add|create|new)\b',
    ).hasMatch(commandHead);
    String? searchQuery;
    var commandForMatching = normalizedCommand;
    if (searchCommand) {
      final queryMatch = RegExp(
        r'\bfor\s+([^,;]+)$',
        caseSensitive: false,
      ).firstMatch(commandForMatching);
      searchQuery = RegExp(
        r'\bfor\s+([^,;]+)$',
        caseSensitive: false,
      ).firstMatch(rawCommand)?.group(1)?.trim();
      if (queryMatch != null) {
        commandForMatching = commandForMatching.replaceRange(
          queryMatch.start,
          queryMatch.end,
          ' ',
        );
      }
    }

    final nameMatch = hasAddFieldsCue
        ? RegExp(
            r'\b(?:name|named)\s*[:=]?\s*([^,;]+?)(?=\s+(?:phone|mobile|number)\b|[,;]|$)',
            caseSensitive: false,
          ).firstMatch(commandForMatching)
        : null;
    final parsedName = hasAddFieldsCue
        ? RegExp(
            r'\b(?:name|named)\s*[:=]?\s*([^,;]+?)(?=\s+(?:phone|mobile|number)\b|[,;]|$)',
            caseSensitive: false,
          ).firstMatch(rawCommand)?.group(1)?.trim()
        : null;
    if (nameMatch != null) {
      commandForMatching = commandForMatching.replaceRange(
        nameMatch.start,
        nameMatch.end,
        ' ',
      );
    }
    final phoneMatch = hasAddFieldsCue
        ? RegExp(
            r'\b(?:phone|mobile)(?:\s+number)?\s*[:=]?\s*(\+?[0-9][0-9 ()-]*)',
            caseSensitive: false,
          ).firstMatch(commandForMatching)
        : null;
    final parsedPhone = hasAddFieldsCue
        ? RegExp(
            r'\b(?:phone|mobile)(?:\s+number)?\s*[:=]?\s*(\+?[0-9][0-9 ()-]*)',
            caseSensitive: false,
          ).firstMatch(rawCommand)?.group(1)?.trim()
        : null;
    if (phoneMatch != null) {
      commandForMatching = commandForMatching.replaceRange(
        phoneMatch.start,
        phoneMatch.end,
        ' ',
      );
    }
    final words = RegExp(
      r'[a-z0-9]+|[\u0B80-\u0BFF]+',
    ).allMatches(commandForMatching).map((match) => match[0]!).toList();

    final targets = <String>{
      if (words.any(_employeeWords.contains)) 'employees',
      if (words.any(_customerWords.contains)) 'customers',
      if (words.any(_amcWords.contains)) 'amc',
    };
    final isTargetOnly = words.length == 1 && targets.isNotEmpty;
    final hasNavigationCue =
        words.any(_openWords.contains) ||
        words.any(_searchWords.contains) ||
        (targets.isNotEmpty && words.any(_addWords.contains)) ||
        (targets.isNotEmpty && words.any(_otherActionWords.contains)) ||
        isTargetOnly;
    if (!hasNavigationCue && !isTargetOnly) {
      return const VoiceNavigationMatch(
        status: VoiceNavigationStatus.notNavigation,
      );
    }
    if (!isAllowed(isStaff: isStaff, isAdmin: isAdmin)) {
      return const VoiceNavigationMatch(status: VoiceNavigationStatus.denied);
    }

    final addCommand = words.any(_addWords.contains);
    final openCommand = words.any(_openWords.contains);
    if (targets.length != 1 ||
        (addCommand && openCommand) ||
        (searchCommand && (addCommand || openCommand))) {
      return _unclear(language);
    }
    final recognizedWords = {
      ..._employeeWords,
      ..._customerWords,
      ..._amcWords,
      ..._addWords,
      ..._openWords,
      ..._searchWords,
      ..._otherActionWords,
      ..._fillerWords,
      if (addCommand) ..._nameWords,
      if (addCommand) ..._phoneWords,
    };
    if (words.any((word) => !recognizedWords.contains(word))) {
      return _unclear(language);
    }

    final target = targets.single;
    if (target == 'amc') {
      if (addCommand || searchCommand || !openCommand) {
        return _unclear(language);
      }
      return _matched(
        VoiceNavigationAction.openAmc,
        'Open AMC',
        'AMC alerts',
        language: language,
      );
    }
    if (target == 'employees') {
      if (addCommand) {
        final fields = <String, String>{};
        if (parsedName != null && parsedName.isNotEmpty) {
          fields['name'] = parsedName;
        }
        final phoneDigits = parsedPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
        if (phoneDigits.length >= 7 && phoneDigits.length <= 15) {
          fields['phone'] = parsedPhone!;
        } else if (parsedPhone != null) {
          return _unclear(language);
        }
        return _matched(
          VoiceNavigationAction.addEmployee,
          'Add employee',
          'Employee form',
          language: language,
          formFields: fields,
        );
      }
      if (searchCommand) {
        if (searchQuery == null || searchQuery.isEmpty) {
          return _unclear(language);
        }
        return _matched(
          VoiceNavigationAction.searchEmployees,
          'Search employees',
          'Employees',
          language: language,
          searchQuery: searchQuery,
        );
      }
      if (openCommand) {
        return _matched(
          VoiceNavigationAction.openEmployees,
          'Open employees',
          'Employees',
          language: language,
        );
      }
      return _unclear(language);
    }
    if (target == 'customers') {
      if (addCommand) {
        final fields = <String, String>{};
        if (parsedName != null && parsedName.isNotEmpty) {
          fields['name'] = parsedName;
        }
        final phoneDigits = parsedPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
        if (phoneDigits.length >= 7 && phoneDigits.length <= 15) {
          fields['phone'] = parsedPhone!;
        } else if (parsedPhone != null) {
          return _unclear(language);
        }
        return _matched(
          VoiceNavigationAction.addCustomer,
          'Add customer',
          'Customer form',
          language: language,
          formFields: fields,
        );
      }
      if (searchCommand) {
        if (searchQuery == null || searchQuery.isEmpty) {
          return _unclear(language);
        }
        return _matched(
          VoiceNavigationAction.searchCustomers,
          'Search customers',
          'Customers',
          language: language,
          searchQuery: searchQuery,
        );
      }
      if (openCommand) {
        return _matched(
          VoiceNavigationAction.openCustomers,
          'Show customers',
          'Customers',
          language: language,
        );
      }
    }
    return _unclear(language);
  }

  static VoiceNavigationMatch _matched(
    VoiceNavigationAction action,
    String command,
    String destination, {
    String language = 'en',
    Map<String, String> formFields = const {},
    String? searchQuery,
  }) => VoiceNavigationMatch(
    status: VoiceNavigationStatus.matched,
    intent: VoiceNavigationIntent(
      action: action,
      understoodCommand: command,
      destination: destination,
      formFields: formFields,
      searchQuery: searchQuery,
      language: language,
    ),
  );

  static VoiceNavigationMatch _unclear(String language) => VoiceNavigationMatch(
    status: VoiceNavigationStatus.unclear,
    options: language == 'ta' ? _tanglishCommands : supportedCommands,
  );
}
