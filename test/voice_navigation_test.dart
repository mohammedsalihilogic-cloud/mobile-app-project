import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/features/ai_workspace/voice_navigation.dart';

void main() {
  const commands = {
    'open employees': VoiceNavigationAction.openEmployees,
    'add employee': VoiceNavigationAction.addEmployee,
    'add employee name Ana Smith phone 9876543210':
        VoiceNavigationAction.addEmployee,
    'show customers': VoiceNavigationAction.openCustomers,
    'create client': VoiceNavigationAction.addCustomer,
    'add customer name Acme Ltd phone 9876543210':
        VoiceNavigationAction.addCustomer,
    'open AMC': VoiceNavigationAction.openAmc,
    'search employees for Ana': VoiceNavigationAction.searchEmployees,
    'find customers for Acme Ltd': VoiceNavigationAction.searchCustomers,
    'பணியாளர்களை காட்டு': VoiceNavigationAction.openEmployees,
    'employee add pannu': VoiceNavigationAction.addEmployee,
    'வாடிக்கையாளர்களை காட்டு': VoiceNavigationAction.openCustomers,
    'customer add pannunga': VoiceNavigationAction.addCustomer,
    'AMC open pannu': VoiceNavigationAction.openAmc,
  };

  test('matches supported commands to existing destinations', () {
    for (final entry in commands.entries) {
      final result = VoiceNavigationMatcher.match(
        entry.key,
        isStaff: true,
        isAdmin: false,
      );

      expect(result.status, VoiceNavigationStatus.matched, reason: entry.key);
      expect(result.intent?.action, entry.value, reason: entry.key);
    }
  });

  test('extracts only explicitly labeled add fields and search terms', () {
    final employee = VoiceNavigationMatcher.match(
      'add employee name Ana Smith phone +1 (555) 123-4567',
      isStaff: true,
      isAdmin: false,
    );
    expect(employee.intent?.formFields, {
      'name': 'Ana Smith',
      'phone': '+1 (555) 123-4567',
    });

    final customer = VoiceNavigationMatcher.match(
      'add customer name Acme Ltd phone 9876543210',
      isStaff: true,
      isAdmin: false,
    );
    expect(customer.intent?.formFields, {
      'name': 'Acme Ltd',
      'phone': '9876543210',
    });

    final search = VoiceNavigationMatcher.match(
      'search customers for Acme Ltd',
      isStaff: true,
      isAdmin: false,
    );
    expect(search.intent?.searchQuery, 'Acme Ltd');
  });

  test('ambiguous and unsupported navigation requests show options', () {
    for (final command in [
      'open payroll',
      'show employees and customers',
      'add customer Acme Ltd',
      'search customers',
      'add employee name Ana phone 123',
      'delete customer Acme Ltd',
    ]) {
      final result = VoiceNavigationMatcher.match(
        command,
        isStaff: true,
        isAdmin: false,
      );

      expect(result.status, VoiceNavigationStatus.unclear, reason: command);
      expect(result.options, VoiceNavigationMatcher.supportedCommands);
    }
  });

  test('ordinary assistant requests are not treated as navigation', () {
    for (final command in [
      'How many customers are active?',
      'Create Acme Ltd',
      'எனக்கு active customers count சொல்லுங்க',
    ]) {
      final result = VoiceNavigationMatcher.match(
        command,
        isStaff: true,
        isAdmin: false,
      );

      expect(result.status, VoiceNavigationStatus.notNavigation);
    }
  });

  test(
    'unrecognized words in a Tamil navigation request do not get guessed',
    () {
      final result = VoiceNavigationMatcher.match(
        'நாளை பணியாளர்களை காட்டு',
        isStaff: true,
        isAdmin: false,
        language: 'ta',
      );

      expect(result.status, VoiceNavigationStatus.unclear);
      expect(result.options, [
        'employee list pannu',
        'employee thedu pannu',
        'employee add pannu',
        'customer list pannu',
        'customer thedu pannu',
        'customer add pannu',
        'AMC open pannu',
      ]);

      final chosenOption = VoiceNavigationMatcher.match(
        result.options.first,
        isStaff: true,
        isAdmin: false,
        language: 'ta',
      );
      expect(chosenOption.intent?.action, VoiceNavigationAction.openEmployees);
    },
  );

  test('navigation is restricted to staff and admin roles', () {
    final denied = VoiceNavigationMatcher.match(
      'show customers',
      isStaff: false,
      isAdmin: false,
    );
    final adminAllowed = VoiceNavigationMatcher.match(
      'show customers',
      isStaff: false,
      isAdmin: true,
    );

    expect(denied.status, VoiceNavigationStatus.denied);
    expect(adminAllowed.status, VoiceNavigationStatus.matched);
  });
}
