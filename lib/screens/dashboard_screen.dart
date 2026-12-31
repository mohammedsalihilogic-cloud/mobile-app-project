part of '../main.dart';

// DASHBOARD
// ==================================================

bool _homeCelebrationShownThisSession = false;

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int selectedIndex = 0;
  final _employeePageKey = GlobalKey<_EmployeePageState>();
  final _customerPageKey = GlobalKey<_CustomerPageState>();
  String _alertsInitialType = 'All';

  final employees = <Employee>[];
  final customers = <Customer>[];
  final interns = <Intern>[];
  List<Map<String, dynamic>> alerts = [];

  bool loading = true;
  bool celebrate = false;
  String? error;

  @override
  void initState() {
    super.initState();
    loadAll();
  }

  Future<void> loadAll() async {
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getEmployees(),
        ApiService.getCustomers(),
        ApiService.getInterns(),
        ApiService.getAlerts(),
      ]);
      if (!mounted) return;
      setState(() {
        employees
          ..clear()
          ..addAll(
            results[0].map((e) => Employee.fromJson(e as Map<String, dynamic>)),
          );
        customers
          ..clear()
          ..addAll(
            results[1].map((e) => Customer.fromJson(e as Map<String, dynamic>)),
          );
        interns
          ..clear()
          ..addAll(
            results[2].map((e) => Intern.fromJson(e as Map<String, dynamic>)),
          );
        alerts = results[3]
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        if (!_homeCelebrationShownThisSession &&
            alerts.isEmpty &&
            customers.every((customer) => customer.pending <= 0)) {
          celebrate = true;
          _homeCelebrationShownThisSession = true;
        }
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Unable to load dashboard data.';
        loading = false;
      });
      showMsg(context, 'Refresh failed. Your current data is still available.');
    }
  }

  Widget body(List<Widget> pages) {
    if (loading && employees.isEmpty && customers.isEmpty && interns.isEmpty) {
      return Semantics(
        label: 'Loading dashboard',
        child: Skeletonizer(
          enabled: true,
          effect: MediaQuery.disableAnimationsOf(context)
              ? SolidColorEffect(
                  color: context.appPalette.primary.withValues(alpha: .14),
                )
              : null,
          enableSwitchAnimation: !MediaQuery.disableAnimationsOf(context),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Card(
                      child: ListTile(
                        title: Text('Dashboard overview'),
                        subtitle: Text('Loading summary data'),
                      ),
                    ),
                    Row(
                      children: [
                        const Expanded(
                          child: Card(
                            child: ListTile(
                              title: Text('Employees'),
                              subtitle: Text('000'),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.x3),
                        const Expanded(
                          child: Card(
                            child: ListTile(
                              title: Text('Customers'),
                              subtitle: Text('000'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Card(
                      child: ListTile(
                        title: Text('Expiry alerts'),
                        subtitle: Text('Loading alerts'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (error != null &&
        employees.isEmpty &&
        customers.isEmpty &&
        interns.isEmpty &&
        alerts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ErrorRetryCard(
            message:
                'Dashboard data could not be loaded. Check your connection and retry.',
            onRetry: loadAll,
          ),
        ),
      );
    }
    return pages[selectedIndex];
  }

  Widget _tabContent(List<Widget> pages) {
    final page = MediaQuery.disableAnimationsOf(context)
        ? body(pages)
        : PageTransitionSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, primaryAnimation, secondaryAnimation) =>
                FadeThroughTransition(
                  animation: primaryAnimation,
                  secondaryAnimation: secondaryAnimation,
                  child: child,
                ),
            child: KeyedSubtree(
              key: ValueKey(selectedIndex),
              child: body(pages),
            ),
          );
    if (MediaQuery.sizeOf(context).width <= 800) return page;
    NavigationRailDestination railDestination(
      String label,
      IconData icon,
      IconData selectedIcon,
    ) => NavigationRailDestination(
      icon: Tooltip(message: label, child: Icon(icon)),
      selectedIcon: Tooltip(message: label, child: Icon(selectedIcon)),
      label: Text(label),
    );
    return Row(
      children: [
        NavigationRail(
          selectedIndex: selectedIndex,
          labelType: NavigationRailLabelType.all,
          minWidth: 76,
          groupAlignment: -1,
          onDestinationSelected: (index) {
            if (index == 4) {
              _selectTab(index);
            } else {
              setState(() => selectedIndex = index);
            }
          },
          destinations: [
            railDestination('Home', Icons.dashboard_outlined, Icons.dashboard),
            railDestination('Employees', Icons.people_outline, Icons.people),
            railDestination('Clients', Icons.business_outlined, Icons.business),
            railDestination('Interns', Icons.school_outlined, Icons.school),
            railDestination(
              'Alerts',
              Icons.notifications_outlined,
              Icons.notifications,
            ),
          ],
        ),
        const VerticalDivider(width: 1),
        Expanded(child: page),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final pages = [
      dashboardContent(),
      EmployeePage(
        key: _employeePageKey,
        employees: employees,
        onChanged: refresh,
      ),
      CustomerPage(
        key: _customerPageKey,
        customers: customers,
        onChanged: refresh,
      ),
      InternPage(interns: interns, onChanged: refresh),
      AlertsPage(
        alerts: alerts,
        customers: customers,
        onRefresh: loadAll,
        initialType: _alertsInitialType,
      ),
      AiPhase7Hub(onNavigate: _handleVoiceNavigation),
    ];

    return Scaffold(
      body: AppBackground(child: _tabContent(pages)),
      bottomNavigationBar: MediaQuery.sizeOf(context).width > 800
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: palette.background.withValues(alpha: .64),
                boxShadow: [
                  BoxShadow(
                    color: palette.glassShadow.withValues(alpha: .26),
                    blurRadius: 18,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(28),
                  blurSigma: AppBlur.subtle,
                  enableBlur: true,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SizedBox(
                    height: 68,
                    child: Row(
                      children: [
                        Expanded(
                          child: _BottomNavItem(
                            icon: Icons.home_rounded,
                            label: 'Home',
                            selected: selectedIndex == 0,
                            onTap: () => setState(() => selectedIndex = 0),
                          ),
                        ),
                        Expanded(
                          child: _BottomNavItem(
                            icon: Icons.people_rounded,
                            label: 'Employees',
                            selected: selectedIndex == 1,
                            onTap: () => setState(() => selectedIndex = 1),
                          ),
                        ),
                        Expanded(
                          child: _BottomNavItem(
                            icon: Icons.business_rounded,
                            label: 'Customers',
                            selected: selectedIndex == 2,
                            onTap: () => setState(() => selectedIndex = 2),
                          ),
                        ),
                        Expanded(
                          child: _BottomNavItem(
                            icon: Icons.notifications_rounded,
                            label: 'Alerts',
                            badgeCount: alerts.length,
                            selected: selectedIndex == 4,
                            onTap: () => _selectTab(4),
                          ),
                        ),
                        Expanded(
                          child: _BottomNavItem(
                            icon: Icons.grid_view_rounded,
                            label: 'More',
                            selected: selectedIndex == 3 || selectedIndex == 5,
                            onTap: () => _openMoreSheet(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  void refresh() => setState(() {});

  void _selectTab(int index, {String alertType = 'All'}) {
    setState(() {
      selectedIndex = index;
      _alertsInitialType = alertType;
    });
  }

  void _handleVoiceNavigation(VoiceNavigationIntent intent) {
    voiceNavigationDebugLog(
      'dashboard handler received action=${intent.action.name}',
    );
    final isStaff = ApiService.isStaff;
    final isAdmin = ApiService.isAdmin;
    final allowed = VoiceNavigationMatcher.isAllowed(
      isStaff: isStaff,
      isAdmin: isAdmin,
    );
    voiceNavigationDebugLog(
      'dashboard permission recheck staff=$isStaff, admin=$isAdmin, allowed=$allowed',
    );
    if (!allowed) {
      showMsg(context, 'Voice navigation is not available for this account.');
      return;
    }

    showMsg(context, 'Voice command understood: ${intent.understoodCommand}');
    switch (intent.action) {
      case VoiceNavigationAction.openEmployees:
        voiceNavigationDebugLog('dashboard switching to Employees tab');
        _selectTab(1);
        voiceNavigationDebugLog(
          'dashboard destination selected; selectedIndex=$selectedIndex',
        );
        return;
      case VoiceNavigationAction.searchEmployees:
        voiceNavigationDebugLog('dashboard switching to employee search');
        _selectTab(1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final page = _employeePageKey.currentState;
          if (page == null) {
            voiceNavigationDebugLog('employee search page state unavailable');
            showMsg(context, 'The employee search could not be opened.');
            return;
          }
          page.setSearchQuery(intent.searchQuery!);
        });
        return;
      case VoiceNavigationAction.addEmployee:
        voiceNavigationDebugLog('dashboard switching to Employee form');
        _selectTab(1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final page = _employeePageKey.currentState;
          if (page == null) {
            voiceNavigationDebugLog('employee form page state unavailable');
            showMsg(context, 'The employee form could not be opened.');
            return;
          }
          voiceNavigationDebugLog('employee page mounted; opening voice form');
          unawaited(
            page.openVoiceForm(
              voiceFields: {
                'Employee Name': ?intent.formFields['name'],
                'Phone Number': ?intent.formFields['phone'],
              },
              voiceLanguage: intent.language,
            ),
          );
        });
        return;
      case VoiceNavigationAction.openCustomers:
        voiceNavigationDebugLog('dashboard switching to Customers tab');
        _selectTab(2);
        voiceNavigationDebugLog(
          'dashboard destination selected; selectedIndex=$selectedIndex',
        );
        return;
      case VoiceNavigationAction.searchCustomers:
        voiceNavigationDebugLog('dashboard switching to customer search');
        _selectTab(2);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final page = _customerPageKey.currentState;
          if (page == null) {
            voiceNavigationDebugLog('customer search page state unavailable');
            showMsg(context, 'The customer search could not be opened.');
            return;
          }
          page.setSearchQuery(intent.searchQuery!);
        });
        return;
      case VoiceNavigationAction.addCustomer:
        voiceNavigationDebugLog('dashboard switching to Customer form');
        _selectTab(2);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final page = _customerPageKey.currentState;
          if (page == null) {
            voiceNavigationDebugLog('customer form page state unavailable');
            showMsg(context, 'The customer form could not be opened.');
            return;
          }
          voiceNavigationDebugLog('customer page mounted; opening voice form');
          unawaited(
            page.openVoiceForm(
              voiceFields: {
                'Company / Client Name': ?intent.formFields['name'],
                'Phone Number': ?intent.formFields['phone'],
              },
              voiceLanguage: intent.language,
            ),
          );
        });
        return;
      case VoiceNavigationAction.openAmc:
        voiceNavigationDebugLog('dashboard switching to AMC alerts');
        _selectTab(4, alertType: 'AMC');
        voiceNavigationDebugLog(
          'dashboard destination selected; selectedIndex=$selectedIndex',
        );
        return;
    }
  }

  Future<void> _openGlobalSearch(BuildContext context) async {
    final controller = TextEditingController();
    String entity = 'all';
    List<Map<String, dynamic>> results = [];
    bool searching = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Future<void> runSearch() async {
            final query = controller.text.trim();
            if (query.isEmpty) return;
            setSheetState(() {
              searching = true;
              error = null;
            });
            try {
              final result = await AiService.search(query, entity: entity);
              final rows = (result['results'] as List? ?? [])
                  .whereType<Map>()
                  .map((row) => Map<String, dynamic>.from(row))
                  .toList();
              setSheetState(() {
                results = rows;
                searching = false;
              });
            } catch (err) {
              setSheetState(() {
                error = err is ApiException
                    ? err.message
                    : 'Could not search records.';
                searching = false;
              });
            }
          }

          return SafeArea(
            top: false,
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * .78,
              ),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              decoration: BoxDecoration(
                color: sheetContext.appPalette.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: sheetContext.appPalette.glassBorder,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: controller,
                    hintText: 'Search employees, customers, interns',
                    icon: Icons.search_rounded,
                    onChanged: (_) {},
                  ),
                  const SizedBox(height: 10),
                  FilterChips(
                    values: const ['all', 'employees', 'customers', 'interns'],
                    selected: entity,
                    onSelected: (value) {
                      setSheetState(() => entity = value);
                      runSearch();
                    },
                  ),
                  const SizedBox(height: 10),
                  GradientButton(
                    label: 'Search',
                    icon: Icons.search_rounded,
                    busy: searching,
                    onPressed: searching ? null : runSearch,
                  ),
                  const SizedBox(height: 10),
                  if (error != null)
                    ErrorRetryCard(message: error!, onRetry: runSearch)
                  else if (searching)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    )
                  else
                    Flexible(
                      child: results.isEmpty
                          ? const EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No search results',
                              message: 'Enter a name, phone or record detail.',
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: results.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final row = results[index];
                                final type =
                                    row['type']?.toString() ??
                                    row['entity']?.toString() ??
                                    'record';
                                final targetType =
                                    type.toLowerCase() == 'record'
                                    ? row['entity']?.toString() ?? 'record'
                                    : type;
                                final id = int.tryParse(
                                  (type.toLowerCase() == 'record'
                                              ? row['entity_id']
                                              : row['id'])
                                          ?.toString() ??
                                      '',
                                );
                                final title =
                                    row['name']?.toString() ??
                                    row['title']?.toString() ??
                                    'Result';
                                final subtitle =
                                    row['detail']?.toString() ??
                                    row['phone']?.toString() ??
                                    row['role']?.toString() ??
                                    row['product']?.toString() ??
                                    row['domain']?.toString() ??
                                    targetType;
                                return RichCard(
                                  padding: const EdgeInsets.all(12),
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    final kind = targetType.toLowerCase();
                                    if (kind.contains('employee') &&
                                        id != null) {
                                      final matches = employees
                                          .where((item) => item.dbId == id)
                                          .toList();
                                      if (matches.isNotEmpty) {
                                        Navigator.push(
                                          context,
                                          sharedAxisRoute(
                                            EmployeeDetailsPage(
                                              employee: matches.first,
                                              onEdit: () => setState(
                                                () => selectedIndex = 1,
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    } else if (kind.contains('customer') &&
                                        id != null) {
                                      final matches = customers
                                          .where((item) => item.dbId == id)
                                          .toList();
                                      if (matches.isNotEmpty) {
                                        rememberRecentlyViewedCustomer(
                                          matches.first,
                                        );
                                        Navigator.push(
                                          context,
                                          sharedAxisRoute(
                                            CustomerDetailsPage(
                                              customer: matches.first,
                                              onEdit: () => setState(
                                                () => selectedIndex = 2,
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    } else if (kind.contains('intern') &&
                                        id != null) {
                                      final matches = interns
                                          .where((item) => item.dbId == id)
                                          .toList();
                                      if (matches.isNotEmpty) {
                                        Navigator.push(
                                          context,
                                          sharedAxisRoute(
                                            InternDetailsPage(
                                              intern: matches.first,
                                              onEdit: () => setState(
                                                () => selectedIndex = 3,
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                                  child: ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      backgroundColor: context
                                          .appPalette
                                          .primary
                                          .withValues(alpha: .14),
                                      child: Icon(
                                        targetType.toLowerCase().contains(
                                              'employee',
                                            )
                                            ? Icons.people_rounded
                                            : targetType.toLowerCase().contains(
                                                'customer',
                                              )
                                            ? Icons.business_rounded
                                            : Icons.school_rounded,
                                        color: context.appPalette.primary,
                                      ),
                                    ),
                                    title: Text(title),
                                    subtitle: Text(subtitle),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<void> _openMoreSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final palette = sheetContext.appPalette;
        final themeController = AppThemeScope.of(sheetContext);
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(color: palette.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: palette.glassShadow,
                  blurRadius: 24,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.glassBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 14),
                RichCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: sheetContext.appPalette.primary
                            .withValues(alpha: .14),
                        child: Text(
                          initialsFor(
                            ApiService.username?.trim().isNotEmpty == true
                                ? ApiService.username!
                                : 'iLOGIC',
                          ),
                          style: TextStyle(
                            color: sheetContext.appPalette.primary,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ApiService.username?.trim().isNotEmpty == true
                                  ? ApiService.username!
                                  : 'iLOGIC TECH',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(sheetContext).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Staff workspace',
                              style: Theme.of(sheetContext).textTheme.bodySmall
                                  ?.copyWith(
                                    color:
                                        sheetContext.appPalette.textSecondary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Logout',
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          final navigator = Navigator.of(context);
                          await ApiService.logout();
                          if (!mounted) return;
                          navigator.pushReplacement(
                            sharedAxisRoute(const LoginPage()),
                          );
                        },
                        style: IconButton.styleFrom(
                          backgroundColor: context.appPalette.danger.withValues(
                            alpha: .09,
                          ),
                          foregroundColor: context.appPalette.danger,
                        ),
                        icon: const Icon(Icons.logout_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                RichCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.contrast_rounded,
                        color: sheetContext.appPalette.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Appearance',
                          style: Theme.of(sheetContext).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<ThemeMode>(
                          value: themeController.themeMode,
                          borderRadius: BorderRadius.circular(16),
                          items: const [
                            DropdownMenuItem(
                              value: ThemeMode.system,
                              child: Text('System'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.light,
                              child: Text('Light'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.dark,
                              child: Text('Dark'),
                            ),
                          ],
                          onChanged: (mode) {
                            if (mode != null) {
                              _changeThemeMode(sheetContext, mode);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1,
                  children: [
                    _MoreGridItem(
                      icon: Icons.school_rounded,
                      label: 'Interns',
                      color: AppColors.teal,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        setState(() => selectedIndex = 3);
                      },
                    ),
                    _MoreGridItem(
                      icon: Icons.auto_awesome_rounded,
                      label: 'AI',
                      color: palette.primary,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        setState(() => selectedIndex = 5);
                      },
                    ),
                    _MoreGridItem(
                      icon: Icons.notifications_rounded,
                      label: 'Alerts',
                      color: AppColors.orange,
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _selectTab(4);
                      },
                    ),
                    if (ApiService.isAdmin)
                      _MoreGridItem(
                        icon: Icons.admin_panel_settings_rounded,
                        label: 'Admin',
                        color: AppColors.purple,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(
                            context,
                          ).push(sharedAxisRoute(const AdminConsolePage()));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _changeThemeMode(BuildContext context, ThemeMode mode) async {
    try {
      await AppThemeScope.of(context).setThemeMode(mode);
    } catch (error) {
      if (context.mounted) {
        showMsg(context, 'Could not save your appearance setting: $error');
      }
    }
  }

  Widget dashboardContent() {
    final pending = customers.fold<double>(
      0,
      (sum, customer) => sum + customer.pending,
    );
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final now = DateTime.now();
    final monthlyPurchases = List<double>.generate(6, (index) {
      final month = DateTime(now.year, now.month - 5 + index);
      return customers
          .where((customer) {
            final purchased = DateTime.tryParse(customer.purchaseDate);
            return purchased?.year == month.year &&
                purchased?.month == month.month;
          })
          .fold<double>(
            0,
            (sum, customer) =>
                sum + (double.tryParse(customer.totalAmount) ?? 0),
          );
    });
    final expiredAlerts = alerts
        .where((a) => ((a['days_left'] as num?)?.toInt() ?? 9999) < 0)
        .length;
    final soonAlerts = alerts.where((a) {
      final days = (a['days_left'] as num?)?.toInt() ?? 9999;
      return days >= 0 && days <= 7;
    }).length;
    final dueCustomers = customers
        .where((customer) => customer.pending > 0)
        .length;

    return RefreshIndicator(
      onRefresh: loadAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: 92),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 300;
                        final controlSize = compact ? 40.0 : 44.0;
                        final gap = compact ? 5.0 : 8.0;
                        final logoWidth = compact ? 112.0 : 128.0;
                        return Row(
                          children: [
                            BrandWordmark(width: logoWidth, height: 52),
                            SizedBox(width: gap),
                            _HeaderSquareButton(
                              size: controlSize,
                              tooltip: 'Search',
                              icon: Icons.search_rounded,
                              onPressed: () => _openGlobalSearch(context),
                            ),
                            SizedBox(width: gap),
                            _HeaderSquareButton(
                              size: controlSize,
                              tooltip: 'Alerts',
                              icon: Icons.notifications_none_rounded,
                              onPressed: () => _selectTab(4),
                            ),
                            SizedBox(width: gap),
                            PopupMenuButton<_HomeMenuAction>(
                              tooltip: 'Menu',
                              position: PopupMenuPosition.under,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: _HomeMenuAction.refresh,
                                  child: ListTile(
                                    leading: Icon(Icons.refresh_rounded),
                                    title: Text('Refresh'),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _HomeMenuAction.logout,
                                  child: ListTile(
                                    leading: Icon(Icons.logout_rounded),
                                    title: Text('Logout'),
                                  ),
                                ),
                              ],
                              onSelected: (action) async {
                                if (action == _HomeMenuAction.refresh) {
                                  await loadAll();
                                } else {
                                  final navigator = Navigator.of(context);
                                  await ApiService.logout();
                                  if (!mounted) return;
                                  navigator.pushReplacement(
                                    sharedAxisRoute(const LoginPage()),
                                  );
                                }
                              },
                              child: Container(
                                width: controlSize,
                                height: controlSize,
                                decoration: BoxDecoration(
                                  color: context.appPalette.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: context.appPalette.glassBorder,
                                  ),
                                ),
                                child: Icon(
                                  Icons.more_horiz_rounded,
                                  color: context.appPalette.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Work Smart. Grow Together.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: context.appPalette.textSecondary,
                        fontSize: 9,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_month_outlined,
                          size: 16,
                          color: context.appPalette.primary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatMediumDate(now),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: context.appPalette.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$greeting 👋${ApiService.username != null && ApiService.username!.trim().isNotEmpty ? ', ${ApiService.username}' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DashboardHero(
                    greeting: greeting,
                    username: ApiService.username,
                    now: now,
                  ),
                  const SizedBox(height: 10),
                  if (sessionRecentlyViewedCustomers.isNotEmpty)
                    _recentlyViewedStrip(),
                  _TodayFocusCard(
                    expiredCount: expiredAlerts,
                    soonCount: soonAlerts,
                    pendingCount: dueCustomers,
                    onTap: () => _selectTab(4),
                  ),
                  const SizedBox(height: 10),
                  _TodayListCard(
                    customers: customers,
                    employees: employees,
                    onOpenCustomer: (customer) {
                      rememberRecentlyViewedCustomer(customer);
                      Navigator.push(
                        context,
                        sharedAxisRoute(
                          CustomerDetailsPage(
                            customer: customer,
                            onEdit: () => setState(() => selectedIndex = 2),
                          ),
                        ),
                      );
                    },
                    onOpenEmployee: (employee) {
                      Navigator.push(
                        context,
                        sharedAxisRoute(
                          EmployeeDetailsPage(
                            employee: employee,
                            onEdit: () => setState(() => selectedIndex = 1),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  _DashboardQuickActions(
                    onEmployee: () => setState(() => selectedIndex = 1),
                    onCustomer: () => setState(() => selectedIndex = 2),
                    onIntern: () => setState(() => selectedIndex = 3),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Office at a glance',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.38,
                    children: [
                      statCard(
                        'Employees',
                        employees.length.toString(),
                        Icons.people_outline_rounded,
                        context.appPalette.primary,
                        0,
                        1,
                      ),
                      statCard(
                        'Customers',
                        customers.length.toString(),
                        Icons.business_outlined,
                        const Color(0xFF7252A5),
                        1,
                        2,
                      ),
                      statCard(
                        'Interns',
                        interns.length.toString(),
                        Icons.school_outlined,
                        AppColors.teal,
                        2,
                        3,
                      ),
                      statCard(
                        'Renewals',
                        (expiredAlerts + soonAlerts).toString(),
                        Icons.account_balance_wallet_outlined,
                        AppColors.orange,
                        3,
                        4,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _PremiumDashboardSummary(
                    customers: customers,
                    alerts: alerts,
                  ),
                  const SizedBox(height: 18),
                  _WorkspacePulseCard(
                    employees: employees.length,
                    clients: customers.length,
                    interns: interns.length,
                    alerts: alerts.length,
                    pending: pending,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Payments',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _PaymentsCard(values: monthlyPurchases),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget statCard(
    String title,
    String value,
    IconData icon,
    Color color,
    int index,
    int destination,
  ) {
    final cardTints = Theme.of(context).brightness == Brightness.dark
        ? const [
            Color(0xFF171B26),
            Color(0xFF1B202C),
            Color(0xFF1E2432),
            Color(0xFF202635),
          ]
        : const [
            AppColors.statBlue,
            AppColors.statPurple,
            AppColors.statTeal,
            AppColors.statOrange,
          ];
    final numericValue = double.tryParse(
      value.replaceAll(RegExp(r'[^0-9.]'), ''),
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return _DashboardStagger(
      delay: Duration(milliseconds: index * 45),
      child: Material(
        color: context.appPalette.glassFill,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => setState(() => selectedIndex = destination),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.appPalette.glassBorder),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  cardTints[index],
                  cardTints[index].withValues(alpha: .92),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: context.appPalette.glassShadow.withValues(alpha: .28),
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: context.appPalette.surface.withValues(
                          alpha: .72,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: color, size: 21),
                    ),
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: context.appPalette.surface.withValues(
                          alpha: .82,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: color,
                        size: 17,
                      ),
                    ),
                  ],
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: reduceMotion
                      ? Text(
                          value,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        )
                      : numericValue == null
                      ? Text(value)
                      : AnimatedCounter(
                          value: numericValue,
                          prefix: title.toLowerCase().contains('dues')
                              ? '₹'
                              : '',
                          indianGrouping: title.toLowerCase().contains('dues'),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: context.appPalette.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recentlyViewedStrip() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
    child: SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: sessionRecentlyViewedCustomers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final customer = sessionRecentlyViewedCustomers[index];
          return SizedBox(
            width: 66,
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                sharedAxisRoute(
                  CustomerDetailsPage(
                    customer: customer,
                    onEdit: () => setState(() => selectedIndex = 2),
                  ),
                ),
              ),
              borderRadius: BorderRadius.circular(16),
              child: Column(
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: ClientStatusAvatar(
                      customer: customer,
                      showLabel: false,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    customer.companyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

enum _HomeMenuAction { refresh, logout }

class _TodayListCard extends StatelessWidget {
  final List<Customer> customers;
  final List<Employee> employees;
  final ValueChanged<Customer> onOpenCustomer;
  final ValueChanged<Employee> onOpenEmployee;

  const _TodayListCard({
    required this.customers,
    required this.employees,
    required this.onOpenCustomer,
    required this.onOpenEmployee,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final items =
        <
          ({
            Customer? customer,
            Employee? employee,
            String name,
            String label,
            Color color,
          })
        >[];
    for (final customer in customers) {
      final followUp = DateTime.tryParse(customer.nextFollowUpDate);
      if (followUp != null &&
          !DateTime(
            followUp.year,
            followUp.month,
            followUp.day,
          ).isAfter(today)) {
        final followUpDay = DateTime(
          followUp.year,
          followUp.month,
          followUp.day,
        );
        items.add((
          customer: customer,
          employee: null,
          name: customer.companyName,
          label: followUpDay == today ? 'Follow-up today' : 'Follow-up overdue',
          color: followUpDay == today
              ? context.appPalette.primary
              : context.appPalette.danger,
        ));
      }
      final due = DateTime.tryParse(customer.paymentDueDate);
      if (due != null &&
          !DateTime(due.year, due.month, due.day).isAfter(today) &&
          customer.pending > 0) {
        items.add((
          customer: customer,
          employee: null,
          name: customer.companyName,
          label: DateTime(due.year, due.month, due.day) == today
              ? 'Payment due today'
              : 'Payment overdue',
          color: context.appPalette.danger,
        ));
      }
    }
    for (final employee in employees) {
      final status = employee.employmentStatus.toLowerCase();
      if (status == 'resigned' || status == 'terminated') continue;
      final birthDate = DateTime.tryParse(employee.dob);
      if (birthDate != null &&
          birthDate.month == today.month &&
          birthDate.day == today.day) {
        items.add((
          customer: null,
          employee: employee,
          name: employee.name,
          label: 'Birthday today',
          color: AppColors.teal,
        ));
      }
      final joined = DateTime.tryParse(employee.joiningDate);
      if (joined != null &&
          today.year > joined.year &&
          joined.month == today.month &&
          joined.day == today.day) {
        items.add((
          customer: null,
          employee: employee,
          name: employee.name,
          label: 'Work anniversary',
          color: context.appPalette.primary,
        ));
      }
    }

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Today',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusBadge(
                label: '${items.length} items',
                color: context.appPalette.primary,
                icon: Icons.today_rounded,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text(
              'No birthdays, anniversaries, follow-ups or payments due today.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.appPalette.textSecondary,
              ),
            )
          else
            ...items
                .take(4)
                .map(
                  (item) => InkWell(
                    onTap: () {
                      if (item.customer != null) {
                        onOpenCustomer(item.customer!);
                      } else if (item.employee != null) {
                        onOpenEmployee(item.employee!);
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: item.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: item.color,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: context.appPalette.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

class _DashboardHero extends StatelessWidget {
  final String greeting;
  final String? username;
  final DateTime now;

  const _DashboardHero({
    required this.greeting,
    required this.username,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final evening = now.hour >= 17;
    final name = username?.trim().isNotEmpty == true ? username! : '';
    return Container(
      height: 118,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: evening
              ? [
                  Color.lerp(
                    context.appPalette.gradientStart,
                    context.appPalette.surface,
                    .22,
                  )!,
                  Color.lerp(
                    context.appPalette.gradientEnd,
                    context.appPalette.primary,
                    .25,
                  )!,
                ]
              : [
                  context.appPalette.gradientStart,
                  context.appPalette.gradientEnd,
                ],
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(34),
          top: Radius.circular(22),
        ),
        boxShadow: [
          BoxShadow(
            color: context.appPalette.gradientStart.withValues(alpha: .28),
            blurRadius: 20,
            offset: Offset(0, 9),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: 18,
            top: 18,
            child: CustomPaint(
              size: const Size(74, 74),
              painter: _SkyArtPainter(evening: evening),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 120, 14),
            child: AnimatedSwitcher(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey('$greeting-$name'),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$greeting${name.isNotEmpty ? ', $name' : ''}!',
                    maxLines: 2,
                    overflow: TextOverflow.visible,
                    style: const TextTheme().titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    MaterialLocalizations.of(context).formatFullDate(now),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xE6FFFFFF),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminConsolePage extends StatefulWidget {
  const AdminConsolePage({super.key});

  @override
  State<AdminConsolePage> createState() => _AdminConsolePageState();
}

class _AdminConsolePageState extends State<AdminConsolePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _logs = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        ApiService.getAdminUsers(),
        ApiService.getAuditLogs(),
      ]);
      if (!mounted) return;
      setState(() {
        _users = values[0]
            .map((x) => Map<String, dynamic>.from(x as Map))
            .toList();
        _logs = values[1]
            .map((x) => Map<String, dynamic>.from(x as Map))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _userDialog([Map<String, dynamic>? user]) async {
    final formKey = GlobalKey<FormState>();
    final username = TextEditingController(text: user?['username'] ?? '');
    final email = TextEditingController(text: user?['email'] ?? '');
    final password = TextEditingController();
    var role = (user?['role'] as String?) ?? 'Staff';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            user == null ? 'Add staff account' : 'Edit staff account',
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: username,
                    enabled: user == null,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter a username'
                        : null,
                  ),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  if (user == null)
                    TextFormField(
                      controller: password,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password'),
                      validator: (value) => (value ?? '').length < 8
                          ? 'Use at least 8 characters'
                          : null,
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: role,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: const [
                      DropdownMenuItem(value: 'Staff', child: Text('Staff')),
                      DropdownMenuItem(value: 'Admin', child: Text('Admin')),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => role = value ?? role),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final data = <String, dynamic>{
                  'email': email.text.trim(),
                  'role': role,
                  if (user == null) ...{
                    'username': username.text.trim(),
                    'password': password.text,
                  },
                };
                try {
                  if (user == null) {
                    await ApiService.createAdminUser(data);
                  } else {
                    await ApiService.updateAdminUser(user['id'] as int, data);
                  }
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext);
                  await _load();
                } catch (e) {
                  if (!dialogContext.mounted) return;
                  showMsg(dialogContext, 'Could not save account: $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    username.dispose();
    email.dispose();
    password.dispose();
  }

  Future<void> _deleteUser(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: Text('Remove ${user['username']} from staff access?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService.deleteAdminUser(user['id'] as int);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, 'Could not delete account: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Admin console'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
      bottom: TabBar(
        controller: _tabs,
        tabs: const [
          Tab(text: 'Staff accounts'),
          Tab(text: 'Audit log'),
        ],
      ),
    ),
    floatingActionButton: AnimatedBuilder(
      animation: _tabs,
      builder: (context, child) => _tabs.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => _userDialog(),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add account'),
            )
          : const SizedBox.shrink(),
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ErrorRetryCard(message: _error!, onRetry: _load),
            ),
          )
        : TabBarView(
            controller: _tabs,
            children: [
              RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: _users.isEmpty
                      ? const [ListTile(title: Text('No staff accounts yet'))]
                      : _users
                            .map(
                              (user) => Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text(
                                      initialsFor('${user['username']}'),
                                    ),
                                  ),
                                  title: Text('${user['username']}'),
                                  subtitle: Text(
                                    '${user['role']} · ${user['email'] ?? ''}',
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (value) => value == 'edit'
                                        ? _userDialog(user)
                                        : _deleteUser(user),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit role/email'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete account'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                ),
              ),
              RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: _logs.isEmpty
                      ? const [ListTile(title: Text('No audit events yet'))]
                      : _logs
                            .map(
                              (log) => Card(
                                child: ListTile(
                                  leading: const Icon(Icons.history_rounded),
                                  title: Text(
                                    '${log['actor_username'] ?? 'Account'} · ${log['action'] ?? ''}',
                                  ),
                                  subtitle: Text(
                                    '${log['path'] ?? ''}\n${log['created_at'] ?? ''} · HTTP ${log['status_code'] ?? ''}',
                                  ),
                                  isThreeLine: true,
                                ),
                              ),
                            )
                            .toList(),
                ),
              ),
            ],
          ),
  );
}

class _SkyArtPainter extends CustomPainter {
  final bool evening;
  const _SkyArtPainter({required this.evening});

  @override
  void paint(Canvas canvas, Size size) {
    final sky = Paint()
      ..color = evening ? const Color(0xFFFFD6A5) : const Color(0xFFFFE48A);
    canvas.drawCircle(
      Offset(size.width * .72, size.height * .38),
      evening ? 16 : 18,
      sky,
    );
    final cloud = Paint()..color = const Color(0xCCFFFFFF);
    canvas.drawOval(Rect.fromLTWH(4, size.height * .58, 55, 16), cloud);
    canvas.drawCircle(Offset(22, size.height * .58), 10, cloud);
  }

  @override
  bool shouldRepaint(covariant _SkyArtPainter oldDelegate) =>
      oldDelegate.evening != evening;
}

class _MoreGridItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _MoreGridItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => RichCard(
    padding: const EdgeInsets.all(8),
    onTap: onTap,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .11),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 21),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: context.appPalette.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class _DashboardQuickActions extends StatelessWidget {
  final VoidCallback onEmployee;
  final VoidCallback onCustomer;
  final VoidCallback onIntern;

  const _DashboardQuickActions({
    required this.onEmployee,
    required this.onCustomer,
    required this.onIntern,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      _QuickActionCircle(
        label: 'Add employee',
        icon: Icons.person_add_alt_1_rounded,
        color: context.appPalette.primary,
        onTap: onEmployee,
      ),
      _QuickActionCircle(
        label: 'Add customer',
        icon: Icons.person_add_rounded,
        color: AppColors.purple,
        onTap: onCustomer,
      ),
      _QuickActionCircle(
        label: 'Add intern',
        icon: Icons.school_rounded,
        color: AppColors.teal,
        onTap: onIntern,
      ),
    ],
  );
}

class _QuickActionCircle extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionCircle({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_QuickActionCircle> createState() => _QuickActionCircleState();
}

class _QuickActionCircleState extends State<_QuickActionCircle> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapDown: (_) => setState(() => pressed = true),
    onTapUp: (_) => setState(() => pressed = false),
    onTapCancel: () => setState(() => pressed = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: pressed && !MediaQuery.disableAnimationsOf(context) ? .96 : 1,
      duration: const Duration(milliseconds: 100),
      child: SizedBox(
        width: 92,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: .11),
                shape: BoxShape.circle,
                border: Border.all(color: widget.color.withValues(alpha: .18)),
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: .10),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(widget.icon, color: widget.color, size: 23),
            ),
            const SizedBox(height: 5),
            Text(
              widget.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.appPalette.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int badgeCount;
  final bool selected;
  final VoidCallback? onTap;

  const _BottomNavItem({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final palette = context.appPalette;
    final color = selected ? palette.primary : palette.textSecondary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minWidth: 0),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? palette.primary.withValues(alpha: .10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: palette.primary.withValues(alpha: .22),
                    blurRadius: 14,
                    spreadRadius: 1,
                  ),
                ]
              : null,
          border: Border(
            bottom: BorderSide(
              color: selected ? palette.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Badge(
              isLabelVisible: badgeCount > 0,
              label: Text('$badgeCount'),
              child: AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Icon(icon, size: 21, color: color),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontSize: 9,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderSquareButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final double size;

  const _HeaderSquareButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.appPalette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.appPalette.glassBorder),
        ),
        child: Icon(icon, size: 21, color: context.appPalette.textPrimary),
      ),
    ),
  );
}

class _PremiumDashboardSummary extends StatelessWidget {
  final List<Customer> customers;
  final List<Map<String, dynamic>> alerts;

  const _PremiumDashboardSummary({
    required this.customers,
    required this.alerts,
  });

  @override
  Widget build(BuildContext context) {
    final total = customers.fold<double>(
      0,
      (sum, customer) => sum + (double.tryParse(customer.totalAmount) ?? 0),
    );
    final received = customers.fold<double>(
      0,
      (sum, customer) => sum + (double.tryParse(customer.amountReceived) ?? 0),
    );
    final pending = (total - received).clamp(0, double.infinity);
    final receivedFraction = total <= 0 ? 0.0 : received / total;

    var active = 0;
    var expiring = 0;
    var expired = 0;
    final today = DateTime.now();
    for (final customer in customers) {
      final dates = [customer.licenceExpiry, customer.amcExpiry]
          .where((value) => value.trim().isNotEmpty)
          .map(DateTime.tryParse)
          .whereType<DateTime>()
          .toList();
      final days = dates
          .map(
            (date) => DateTime(
              date.year,
              date.month,
              date.day,
            ).difference(DateTime(today.year, today.month, today.day)).inDays,
          )
          .toList();
      if (days.any((value) => value < 0)) {
        expired++;
      } else if (days.any((value) => value <= 30)) {
        expiring++;
      } else {
        active++;
      }
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payments',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 82,
                      child: CustomPaint(
                        painter: _PaymentGaugePainter(
                          receivedFraction,
                          primaryColor: context.appPalette.primary,
                          accentColor: context.appPalette.accent,
                          trackColor: context.appPalette.primary.withValues(
                            alpha: .14,
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${(receivedFraction * 100).round()}%',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              Text(
                                'received',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: context.appPalette.textSecondary,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Text(
                      '₹${received.toStringAsFixed(0)} received',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: context.appPalette.success,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '₹${pending.toStringAsFixed(0)} pending',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: context.appPalette.warning,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Renewals',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _RenewalRing(
                            label: 'Active',
                            value: active,
                            total: customers.length,
                            color: context.appPalette.success,
                            size: 36,
                          ),
                        ),
                        Expanded(
                          child: _RenewalRing(
                            label: 'Soon',
                            value: expiring,
                            total: customers.length,
                            color: context.appPalette.warning,
                            size: 36,
                          ),
                        ),
                        Expanded(
                          child: _RenewalRing(
                            label: 'Expired',
                            value: expired,
                            total: customers.length,
                            color: context.appPalette.danger,
                            size: 36,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Renewal week',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              _RenewalWeekStrip(customers: customers, now: today),
            ],
          ),
        ),
      ],
    );
  }
}

class _PaymentGaugePainter extends CustomPainter {
  final double fraction;
  final Color primaryColor;
  final Color accentColor;
  final Color trackColor;

  const _PaymentGaugePainter(
    this.fraction, {
    required this.primaryColor,
    required this.accentColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(8, 8, size.width - 16, size.height - 8);
    final track = Paint()
      ..color = trackColor
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 3.1415926535, 3.1415926535, false, track);
    final progress = Paint()
      ..shader = LinearGradient(
        colors: [accentColor, primaryColor],
      ).createShader(rect)
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      3.1415926535,
      3.1415926535 * fraction,
      false,
      progress,
    );
  }

  @override
  bool shouldRepaint(covariant _PaymentGaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.trackColor != trackColor;
}

class _RenewalRing extends StatelessWidget {
  final String label;
  final int value;
  final int total;
  final Color color;
  final double size;

  const _RenewalRing({
    required this.label,
    required this.value,
    required this.total,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = total <= 0 ? 0.0 : value / total;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(fraction, color),
            child: Center(
              child: Text(
                '$value',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.appPalette.textSecondary,
                fontSize: 9,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  const _RingPainter(this.fraction, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = color.withValues(alpha: .12)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(size.center(Offset.zero), size.width / 2 - 3, paint);
    final progress = Paint()
      ..color = color
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      rect.deflate(3),
      -3.1415926535 / 2,
      6.28318530718 * fraction,
      false,
      progress,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

class _RenewalWeekStrip extends StatelessWidget {
  final List<Customer> customers;
  final DateTime now;

  const _RenewalWeekStrip({required this.customers, required this.now});

  @override
  Widget build(BuildContext context) {
    final dates = <DateTime>{};
    for (final customer in customers) {
      for (final value in [customer.licenceExpiry, customer.amcExpiry]) {
        final date = DateTime.tryParse(value);
        if (date != null) dates.add(DateTime(date.year, date.month, date.day));
      }
    }
    final start = now.subtract(Duration(days: now.weekday - 1));
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(7, (index) {
        final date = start.add(Duration(days: index));
        final marked = dates.contains(date);
        final selected =
            date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][index],
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.appPalette.textSecondary,
                fontSize: 9,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: selected
                    ? context.appPalette.primary
                    : marked
                    ? context.appPalette.primary.withValues(alpha: .14)
                    : context.appPalette.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: marked
                      ? context.appPalette.primary
                      : context.appPalette.glassBorder,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                '${date.day}',
                style: TextStyle(
                  color: selected
                      ? Colors.white
                      : context.appPalette.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _WorkspacePulseCard extends StatefulWidget {
  final int employees;
  final int clients;
  final int interns;
  final int alerts;
  final double pending;

  const _WorkspacePulseCard({
    required this.employees,
    required this.clients,
    required this.interns,
    required this.alerts,
    required this.pending,
  });

  @override
  State<_WorkspacePulseCard> createState() => _WorkspacePulseCardState();
}

class _WorkspacePulseCardState extends State<_WorkspacePulseCard> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final employees = widget.employees;
    final clients = widget.clients;
    final interns = widget.interns;
    final alerts = widget.alerts;
    final pending = widget.pending;
    final palette = context.appPalette;
    final total = employees + clients + interns;
    final completion = total == 0
        ? 0.0
        : (total - alerts).clamp(0, total).toDouble() / total;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.appPalette.glassFill,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.appPalette.glassBorder),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow.withValues(alpha: .28),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => expanded = !expanded),
            borderRadius: BorderRadius.circular(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: context.appPalette.primary.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.auto_graph_rounded, color: palette.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Workspace pulse',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '$total people across the workspace',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.appPalette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${(completion * 100).round()}%',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: context.appPalette.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: expanded ? .5 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: context.appPalette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: completion,
              minHeight: 7,
              backgroundColor: context.appPalette.primary.withValues(
                alpha: .14,
              ),
              color: context.appPalette.primary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _PulseMetric(
                  icon: Icons.notifications_none_rounded,
                  label: 'Open alerts',
                  value: '$alerts',
                  color: AppColors.orange,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PulseMetric(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Pending',
                  value: pending > 0 ? '₹${pending.toStringAsFixed(0)}' : '₹0',
                  color: AppColors.teal,
                ),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PulseDetail('Employees', '$employees'),
                _PulseDetail('Customers', '$clients'),
                _PulseDetail('Interns', '$interns'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PulseDetail extends StatelessWidget {
  final String label;
  final String value;
  const _PulseDetail(this.label, this.value);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: context.appPalette.primary.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      '$label: $value',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: context.appPalette.primary,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _PulseMetric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _PulseMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.12)),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.appPalette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TodayFocusCard extends StatelessWidget {
  final int expiredCount;
  final int soonCount;
  final int pendingCount;
  final VoidCallback onTap;

  const _TodayFocusCard({
    required this.expiredCount,
    required this.soonCount,
    required this.pendingCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final total = expiredCount + soonCount + pendingCount;
    return Material(
      color: context.appPalette.glassFill,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 112,
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.appPalette.glassBorder),
            boxShadow: [
              BoxShadow(
                color: context.appPalette.glassShadow.withValues(alpha: .18),
                blurRadius: 14,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      total == 0
                          ? 'Great work! Today\'s Focus: All Clear'
                          : 'Today\'s Focus: $total items need attention',
                      maxLines: 2,
                      overflow: TextOverflow.visible,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (expiredCount > 0)
                          _FocusChip(
                            color: context.appPalette.danger,
                            label: '$expiredCount overdue',
                          ),
                        if (soonCount > 0)
                          _FocusChip(
                            color: context.appPalette.warning,
                            label: '$soonCount due soon',
                          ),
                        if (pendingCount > 0)
                          _FocusChip(
                            color: AppColors.orange,
                            label: '$pendingCount payments',
                          ),
                        if (total == 0)
                          _FocusChip(
                            color: context.appPalette.success,
                            label: 'No renewals or dues',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CustomPaint(
                size: const Size(74, 82),
                painter: _LaptopArtPainter(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FocusChip extends StatelessWidget {
  final Color color;
  final String label;

  const _FocusChip({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
    ),
  );
}

class _LaptopArtPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final desk = Paint()..color = const Color(0xFFE1ECFF);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(8, 8, size.width - 16, size.height - 28),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xFF8FB5E9),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(12, 12, size.width - 24, size.height - 36),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0xFFF8FBFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2, size.height - 29, size.width - 4, 10),
        const Radius.circular(5),
      ),
      desk,
    );
    canvas.drawCircle(
      Offset(size.width - 12, 28),
      8,
      Paint()..color = const Color(0xFF58B98A),
    );
    canvas.drawLine(
      Offset(size.width - 12, 36),
      Offset(size.width - 12, 65),
      Paint()
        ..color = const Color(0xFF58B98A)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PaymentsCard extends StatelessWidget {
  final List<double> values;

  const _PaymentsCard({required this.values});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final palette = context.appPalette;
    final maxValue = values.isEmpty
        ? 1.0
        : values.reduce((a, b) => a > b ? a : b);
    final chartMax = maxValue <= 0 ? 1.0 : maxValue * 1.15;
    return Container(
      height: 166,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.glassFill, palette.surface],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.glassBorder),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow.withValues(alpha: .18),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly purchases',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: BarChart(
              BarChartData(
                maxY: chartMax,
                minY: 0,
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= values.length) {
                          return const SizedBox.shrink();
                        }
                        final month = DateTime(
                          now.year,
                          now.month - values.length + 1 + index,
                        );
                        final label = const [
                          'Jan',
                          'Feb',
                          'Mar',
                          'Apr',
                          'May',
                          'Jun',
                          'Jul',
                          'Aug',
                          'Sep',
                          'Oct',
                          'Nov',
                          'Dec',
                        ][month.month - 1];
                        return Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: index == values.length - 1
                                  ? palette.primary
                                  : palette.textSecondary,
                              fontSize: 10,
                              fontWeight: index == values.length - 1
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: List.generate(values.length, (index) {
                  final current = index == values.length - 1;
                  return BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: values[index],
                        width: 16,
                        borderRadius: BorderRadius.circular(5),
                        color: current
                            ? palette.primary
                            : palette.textSecondary.withValues(alpha: .24),
                      ),
                    ],
                  );
                }),
              ),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardStagger extends StatefulWidget {
  final Duration delay;
  final Widget child;

  const _DashboardStagger({required this.delay, required this.child});

  @override
  State<_DashboardStagger> createState() => _DashboardStaggerState();
}

class _DashboardStaggerState extends State<_DashboardStagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      return;
    }
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(animation),
        child: widget.child,
      ),
    );
  }
}

// ==================================================
