part of '../main.dart';

final List<Customer> sessionRecentlyViewedCustomers = [];

void rememberRecentlyViewedCustomer(Customer customer) {
  sessionRecentlyViewedCustomers.removeWhere(
    (item) => item.dbId == customer.dbId || item.clientId == customer.clientId,
  );
  sessionRecentlyViewedCustomers.insert(0, customer);
  if (sessionRecentlyViewedCustomers.length > 8) {
    sessionRecentlyViewedCustomers.removeLast();
  }
}

class ClientStatusAvatar extends StatelessWidget {
  final Customer customer;
  final bool showLabel;

  const ClientStatusAvatar({
    super.key,
    required this.customer,
    this.showLabel = true,
  });

  ({Color color, String label}) statusFor(BuildContext context) {
    final dates = [customer.licenceExpiry, customer.amcExpiry]
        .where((value) => value.trim().isNotEmpty)
        .map(DateTime.tryParse)
        .whereType<DateTime>()
        .map(
          (date) => DateTime(
            date.year,
            date.month,
            date.day,
          ).difference(DateTime.now()).inDays,
        )
        .toList();
    if (dates.any((days) => days < 0)) {
      return (color: context.appPalette.danger, label: 'Expired');
    }
    if (dates.any((days) => days <= 30)) {
      return (color: context.appPalette.warning, label: 'Expiring');
    }
    final inactive = customer.status.toLowerCase() == 'inactive';
    return (
      color: inactive
          ? context.appPalette.textSecondary
          : context.appPalette.success,
      label: inactive ? 'Inactive' : 'Active',
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = statusFor(context);
    final avatar = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: value.color, width: 3),
      ),
      child: CircleAvatar(
        backgroundColor: context.appPalette.primary.withValues(alpha: .14),
        child: Text(
          initialsFor(customer.companyName),
          style: TextStyle(
            color: context.appPalette.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    if (!showLabel) return avatar;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 62, height: 62, child: avatar),
          const SizedBox(height: 4),
          Text(
            value.label,
            style: TextStyle(
              color: value.color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

bool _paymentIsOverdue(String dueDate) {
  final date = DateTime.tryParse(dueDate);
  if (date == null) return false;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return date.isBefore(today);
}

double? _paymentRecordAmount(String raw) {
  try {
    final value = jsonDecode(raw);
    if (value is Map && value['type'] == 'payment') {
      return double.tryParse(value['amount']?.toString() ?? '');
    }
  } catch (_) {}
  return null;
}

String _paymentRecordLabel(String raw) {
  try {
    final value = jsonDecode(raw);
    if (value is Map && value['type'] == 'payment') {
      final amount = double.tryParse(value['amount']?.toString() ?? '') ?? 0;
      final date = value['date']?.toString() ?? '';
      final note = value['note']?.toString().trim() ?? '';
      return 'Part payment: Rs. ${amount.toStringAsFixed(2)} on $date'
          '${note.isEmpty ? '' : ' - $note'}';
    }
  } catch (_) {}
  return raw;
}

String _paymentDueLabel(String dueDate) {
  final date = DateTime.tryParse(dueDate);
  if (date == null) return 'Payment due';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final days = date.difference(today).inDays;
  if (days < 0) return 'Overdue ${-days} days';
  if (days == 0) return 'Due today';
  return 'Due in $days days';
}

class _LedgerMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _LedgerMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: color,
          fontWeight: FontWeight.w900,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: context.appPalette.textSecondary,
        ),
      ),
    ],
  );
}

class _CustomerSummaryItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _CustomerSummaryItem({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w900,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: context.appPalette.textSecondary,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _RenewalCountdown extends StatelessWidget {
  final Customer customer;
  const _RenewalCountdown({required this.customer});

  @override
  Widget build(BuildContext context) {
    final renewals = <({String label, String start, String expiry})>[
      (
        label: 'Licence',
        start: customer.licenceStart,
        expiry: customer.licenceExpiry,
      ),
      (label: 'AMC', start: customer.amcStart, expiry: customer.amcExpiry),
    ].where((entry) => entry.expiry.trim().isNotEmpty).toList();
    if (renewals.isEmpty) return const SizedBox.shrink();
    renewals.sort((a, b) {
      final first = DateTime.tryParse(a.expiry);
      final second = DateTime.tryParse(b.expiry);
      if (first == null) return 1;
      if (second == null) return -1;
      return first.compareTo(second);
    });
    final renewal = renewals.first;
    final expiry = DateTime.tryParse(renewal.expiry);
    if (expiry == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final daysLeft = DateTime(
      expiry.year,
      expiry.month,
      expiry.day,
    ).difference(today).inDays;
    final start = DateTime.tryParse(renewal.start);
    final totalDays = start == null ? 365 : expiry.difference(start).inDays;
    final progress = daysLeft < 0
        ? 0.0
        : (daysLeft / (totalDays > 0 ? totalDays : 365)).clamp(0.0, 1.0);
    final color = daysLeft < 0
        ? context.appPalette.danger
        : daysLeft <= 30
        ? context.appPalette.warning
        : context.appPalette.success;
    return Card(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${renewal.label} renewal',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  daysLeft < 0
                      ? 'Expired ${-daysLeft} days ago'
                      : '$daysLeft days left',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: progress,
              color: color,
              backgroundColor: color.withValues(alpha: 0.14),
            ),
          ],
        ),
      ),
    );
  }
}

// CUSTOMER PAGE
// ==================================================

class CustomerPage extends StatefulWidget {
  final List<Customer> customers;
  final VoidCallback onChanged;

  const CustomerPage({
    super.key,
    required this.customers,
    required this.onChanged,
  });

  @override
  State<CustomerPage> createState() => _CustomerPageState();
}

class _CustomerPageState extends State<CustomerPage> {
  final _searchController = TextEditingController();
  String _query = '';
  Set<String> _statuses = {};
  bool _sortAscending = true;
  String? _refreshError;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void setSearchQuery(String query) {
    setState(() {
      _query = query;
      _searchController.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    });
  }

  Future<void> openForm([Customer? old]) => _openForm(old);

  Future<void> openVoiceForm({
    Map<String, String> voiceFields = const {},
    String voiceLanguage = 'en',
  }) => _openForm(
    null,
    voiceFields: voiceFields,
    voiceInitiated: true,
    voiceLanguage: voiceLanguage,
  );

  Future<void> _openForm(
    Customer? old, {
    Map<String, String> voiceFields = const {},
    bool voiceInitiated = false,
    String voiceLanguage = 'en',
  }) async {
    final result = await Navigator.push<Customer>(
      context,
      sharedAxisRoute(
        CustomerFormPage(
          customer: old,
          initialValues: voiceFields,
          voiceInitiated: voiceInitiated,
          voiceLanguage: voiceLanguage,
        ),
      ),
    );
    if (!mounted || result == null) return;

    setState(() {
      if (old == null) {
        widget.customers.add(result);
      } else {
        final i = widget.customers.indexOf(old);
        if (i >= 0) widget.customers[i] = result;
      }
    });
    widget.onChanged();
    showSuccessMsg(
      context,
      old == null ? 'Customer added.' : 'Customer updated.',
    );
  }

  Future<void> deleteItem(Customer item) async {
    if (!mounted) return;
    final index = widget.customers.indexOf(item);
    if (index < 0) return;
    setState(() => widget.customers.removeAt(index));
    widget.onChanged();
    var undone = false;
    final reason = await ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text('${item.companyName} removed'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                undone = true;
                if (mounted) {
                  setState(() => widget.customers.insert(index, item));
                }
                widget.onChanged();
              },
            ),
          ),
        )
        .closed;
    if (undone || reason == SnackBarClosedReason.action) return;
    try {
      if (item.dbId != null) await ApiService.deleteCustomer(item.dbId!);
      if (mounted) showSuccessMsg(context, 'Customer deleted.');
    } catch (_) {
      if (mounted) {
        setState(
          () => widget.customers.insert(
            index.clamp(0, widget.customers.length),
            item,
          ),
        );
        widget.onChanged();
        showMsg(context, 'Could not delete this customer. It was restored.');
      }
    }
  }

  Future<void> refreshList() async {
    setState(() => _refreshError = null);
    try {
      final rows = await ApiService.getCustomers();
      if (!mounted) return;
      setState(() {
        widget.customers
          ..clear()
          ..addAll(
            rows.map((row) => Customer.fromJson(row as Map<String, dynamic>)),
          );
      });
      widget.onChanged();
    } catch (err) {
      if (mounted) {
        setState(
          () => _refreshError = err is ApiException
              ? err.message
              : 'Could not refresh customers. Try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filterCategories = <String>{
      ...widget.customers.map((customer) => customer.status),
      ...widget.customers.map((customer) => customer.priority),
      ...widget.customers.map((customer) => customer.accountManager),
      ...widget.customers.map((customer) => customer.state),
      ...widget.customers.map((customer) => customer.city),
    }.where((value) => value.trim().isNotEmpty).toList()..sort();
    final customers = widget.customers.where((customer) {
      final text =
          '${customer.companyName} ${customer.clientId} ${customer.contactPerson} ${customer.phone} ${customer.whatsapp} ${customer.email} ${customer.status} ${customer.priority} ${customer.accountManager} ${customer.state} ${customer.city} ${customer.pincode} ${customer.gst} ${customer.product} ${customer.businessType}'
              .toLowerCase();
      return text.contains(_query.toLowerCase()) &&
          (_statuses.isEmpty ||
              [
                customer.status,
                customer.priority,
                customer.accountManager,
                customer.state,
                customer.city,
              ].any(_statuses.contains));
    }).toList();
    customers.sort(
      (a, b) => _sortAscending
          ? a.companyName.toLowerCase().compareTo(b.companyName.toLowerCase())
          : b.companyName.toLowerCase().compareTo(a.companyName.toLowerCase()),
    );
    int activeCount = 0;
    int expiringCount = 0;
    int expiredCount = 0;
    for (final customer in widget.customers) {
      final status = ClientStatusAvatar(
        customer: customer,
        showLabel: false,
      ).statusFor(context);
      if (status.label == 'Expired') {
        expiredCount++;
      } else if (status.label == 'Expiring') {
        expiringCount++;
      } else if (status.label == 'Active') {
        activeCount++;
      }
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Customer'),
      ),
      body: ResponsiveRecordGrid(
        title: 'Clients',
        subtitle: '${widget.customers.length} client records',
        headerIcon: Icons.business_outlined,
        search: SearchPill(
          controller: _searchController,
          hintText: 'Search customers',
          onChanged: (value) => setState(() => _query = value),
          activeFilterCount: _statuses.length,
          onFilter: () => FilterSheet.show(
            context,
            categories: filterCategories,
            selectedCategories: _statuses,
            sortAscending: _sortAscending,
            onApply: (statuses, ascending) => setState(() {
              _statuses = statuses;
              _sortAscending = ascending;
            }),
          ),
        ),
        onRefresh: refreshList,
        errorMessage: _refreshError,
        onRetry: refreshList,
        summary: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            exportToolbar(
              context,
              title: 'Customers',
              fileStem: 'ilogic_customers',
              rows: [
                const [
                  'Client ID',
                  'Company',
                  'Contact Person',
                  'Phone',
                  'Email',
                  'City',
                  'State',
                  'Pincode',
                  'GST',
                  'Product',
                  'Total Amount',
                  'Received Amount',
                  'Balance',
                  'Payment Due Date',
                  'Follow-up Date',
                  'Account Manager',
                  'Priority',
                ],
                ...customers.map(
                  (customer) => [
                    customer.clientId,
                    customer.companyName,
                    customer.contactPerson,
                    customer.phone,
                    customer.email,
                    customer.city,
                    customer.state,
                    customer.pincode,
                    customer.gst,
                    customer.product,
                    customer.totalAmount,
                    customer.amountReceived,
                    customer.pending.toStringAsFixed(2),
                    customer.paymentDueDate,
                    customer.nextFollowUpDate,
                    customer.accountManager,
                    customer.priority,
                  ],
                ),
              ],
            ),
            RichCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: _CustomerSummaryItem(
                      label: 'Active',
                      value: '$activeCount',
                      color: context.appPalette.success,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 38,
                    color: context.appPalette.glassBorder,
                  ),
                  Expanded(
                    child: _CustomerSummaryItem(
                      label: 'Expiring',
                      value: '$expiringCount',
                      color: context.appPalette.warning,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 38,
                    color: context.appPalette.glassBorder,
                  ),
                  Expanded(
                    child: _CustomerSummaryItem(
                      label: 'Expired',
                      value: '$expiredCount',
                      color: context.appPalette.danger,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        hasRecords: widget.customers.isNotEmpty,
        itemCount: customers.length,
        noRecords: const AppEmpty(
          icon: Icons.business_outlined,
          title: 'No Customers Yet',
          subtitle: 'Tap Add Customer to add a customer.',
        ),
        noResults: const BrandEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matching customers',
          message: 'Try another name or status filter.',
        ),
        itemBuilder: (context, index) {
          final customer = customers[index];
          final key = customer.dbId ?? customer.clientId;
          final badge = customer.amcStatus.trim().isNotEmpty
              ? 'AMC ${customer.amcStatus}'
              : customer.licenceType.trim().isNotEmpty
              ? 'Licence ${customer.licenceType}'
              : customer.status;
          return GlassEntrance(
            key: ValueKey('customer-entrance-$key'),
            duration: index < 6
                ? Duration(milliseconds: 190 + index * 25)
                : Duration.zero,
            child: Stack(
              children: [
                Positioned.fill(
                  child: OpenContainer<void>(
                    transitionDuration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 250),
                    closedElevation: 0,
                    openElevation: 0,
                    closedColor: context.appPalette.surface,
                    openColor: context.appPalette.background,
                    openBuilder: (_, _) => CustomerDetailsPage(
                      customer: customer,
                      onEdit: () => openForm(customer),
                    ),
                    closedBuilder: (context, openContainer) => ThumbTile(
                      name: customer.companyName,
                      subtitle: customer.contactPerson.isEmpty
                          ? customer.phone
                          : customer.contactPerson,
                      badge: badge.isEmpty ? 'Client' : badge,
                      badgeIcon: customer.amcStatus.trim().isNotEmpty
                          ? Icons.build_outlined
                          : Icons.vpn_key_outlined,
                      highlightQuery: _query,
                      photo: ClientStatusAvatar(customer: customer),
                      onTap: () {
                        rememberRecentlyViewedCustomer(customer);
                        widget.onChanged();
                        openContainer();
                      },
                      onLongPress: () => showGridRecordActions(
                        context,
                        phone: customer.phone,
                        whatsapp: customer.whatsapp,
                        previewTitle: customer.companyName,
                        previewDetails:
                            'Contact: ${customer.contactPerson}\nPhone: ${customer.phone}\nStatus: ${customer.status}\nLicence expiry: ${customer.licenceExpiry}\nAMC expiry: ${customer.amcExpiry}\nPending: ₹${customer.pending.toStringAsFixed(0)}',
                        onEdit: () => openForm(customer),
                        onDelete: () => deleteItem(customer),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: RecordOverflowMenu(
                    onEdit: () => openForm(customer),
                    onDelete: () => deleteItem(customer),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (customer.pending > 0)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: context.appPalette.danger.withValues(
                              alpha: .09,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '₹${customer.pending.toStringAsFixed(0)} due',
                            style: TextStyle(
                              color: context.appPalette.danger,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (customer.whatsapp.trim().isNotEmpty)
                        IconButton.filledTonal(
                          tooltip: 'WhatsApp ${customer.companyName}',
                          onPressed: () => openContact(
                            context,
                            Uri.parse(
                              'https://wa.me/${customer.whatsapp.replaceAll(RegExp(r'[^0-9+]'), '')}',
                            ),
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: context.appPalette.success
                                .withValues(alpha: .12),
                            foregroundColor: context.appPalette.success,
                            minimumSize: const Size(38, 38),
                          ),
                          icon: const Icon(Icons.chat_rounded, size: 18),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ==================================================
// CUSTOMER FORM
// ==================================================

class CustomerFormPage extends StatefulWidget {
  final Customer? customer;
  final Map<String, String> initialValues;
  final bool voiceInitiated;
  final String voiceLanguage;

  const CustomerFormPage({
    super.key,
    this.customer,
    this.initialValues = const {},
    this.voiceInitiated = false,
    this.voiceLanguage = 'en',
  });

  @override
  State<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends State<CustomerFormPage>
    with SmartFields<CustomerFormPage> {
  final formKey = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  final companyPanController = TextEditingController();
  String existingCompanyPanLast4 = '';
  bool saving = false;
  bool _voiceSummarySpeaking = false;
  bool _dirty = false;
  bool _reviewing = false;
  int _currentStep = 0;
  int _validationAttempt = 0;

  @override
  Map<String, TextEditingController> get smartFields => fields;

  final groups = <String, List<String>>{
    'Company': [
      'Client ID',
      'Company / Client Name',
      'Business Type / Industry',
      'Website',
      'GST Number',
      'Client Status',
    ],
    'Contact Person': [
      'Contact Person',
      'Contact Designation',
      'Phone Number',
      'WhatsApp Number',
      'Alternate Phone',
      'Email',
    ],
    'Address': ['Address', 'City', 'State', 'Pincode'],
    'Source': ['Lead Source', 'Referral Person', 'Demo Date', 'Demo Given By'],
    'Product & Licence': [
      'Product Purchased',
      'Licence Type',
      'Licence Key / Number',
      'Covered Users / Systems',
      'Purchase Date',
      'Licence Start Date',
      'Licence Expiry Date',
    ],
    'AMC': ['AMC Status', 'AMC Start Date', 'AMC Expiry Date', 'AMC Amount'],
    'Payment': [
      'Total Amount',
      'Amount Received',
      'Payment Mode',
      'Payment Terms',
      'Payment Due Date',
    ],
    'Follow-up': [
      'Follow-up Status',
      'Priority',
      'Account Manager',
      'Next Follow-up Date',
      'Notes',
      'WhatsApp Consent',
    ],
  };

  @override
  void initState() {
    super.initState();
    for (final list in groups.values) {
      for (final n in list) {
        fields[n] = TextEditingController();
      }
    }

    final c = widget.customer;
    if (c == null && !widget.voiceInitiated) {
      restoreSessionDraft('customer', fields);
    }
    if (c != null) {
      final values = <String, String>{
        'Client ID': c.clientId,
        'Company / Client Name': c.companyName,
        'Business Type / Industry': c.businessType,
        'Website': c.website,
        'GST Number': c.gst,
        'Client Status': c.status,
        'Contact Person': c.contactPerson,
        'Contact Designation': c.contactDesignation,
        'Phone Number': c.phone,
        'WhatsApp Number': c.whatsapp,
        'Alternate Phone': c.alternatePhone,
        'Email': c.email,
        'Address': c.address,
        'City': c.city,
        'State': c.state,
        'Pincode': c.pincode,
        'Lead Source': c.leadSource,
        'Referral Person': c.referralPerson,
        'Demo Date': c.demoDate,
        'Demo Given By': c.demoGivenBy,
        'Product Purchased': c.product,
        'Licence Type': c.licenceType,
        'Licence Key / Number': c.licenceNumber,
        'Covered Users / Systems': c.coveredUsers,
        'Purchase Date': c.purchaseDate,
        'Licence Start Date': c.licenceStart,
        'Licence Expiry Date': c.licenceExpiry,
        'AMC Status': c.amcStatus,
        'AMC Start Date': c.amcStart,
        'AMC Expiry Date': c.amcExpiry,
        'AMC Amount': c.amcAmount,
        'Total Amount': c.totalAmount,
        'Amount Received': c.amountReceived,
        'Payment Mode': c.paymentMode,
        'Payment Terms': c.paymentTerms,
        'Payment Due Date': c.paymentDueDate,
        'Follow-up Status': c.followUpStatus,
        'Priority': c.priority,
        'Account Manager': c.accountManager,
        'Next Follow-up Date': c.nextFollowUpDate,
        'Notes': c.notes,
        'WhatsApp Consent': (c.whatsappConsent ?? false).toString(),
      };
      for (final entry in values.entries) {
        fields[entry.key]!.text = entry.value;
      }
      if (ApiService.isAdmin) {
        existingCompanyPanLast4 = c.companyPanLast4;
      }
    } else {
      fields['Client ID']!.text =
          'CLI${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      fields['Client Status']!.text = 'Active';
      fields['AMC Status']!.text = 'Not Started';
      fields['WhatsApp Consent']!.text = 'false';
      // defaults the app may replace (autofill / calculation); anything you type stays
      markAuto(['Client ID', 'Client Status', 'AMC Status']);
      fillNextCode('customer', 'Client ID');
    }
    for (final entry in widget.initialValues.entries) {
      if (fields.containsKey(entry.key)) fields[entry.key]!.text = entry.value;
    }
    _dirty = widget.voiceInitiated && widget.initialValues.isNotEmpty;

    watchFields({
      'Phone Number': () => setAuto('WhatsApp Number', val('Phone Number')),
      'Purchase Date': () =>
          setAuto('Licence Start Date', val('Purchase Date')),
      'Licence Start Date': _calcLicenceExpiry,
      'Licence Type': _calcLicenceExpiry,
      'AMC Start Date': _calcAmcExpiry,
      'AMC Expiry Date': _calcAmcStatus,
    });
  }

  Future<void> _confirmVoiceSave() async {
    final confirmed = await showVoiceSaveConfirmation(
      context,
      summary: _voiceSaveSummary(),
      language: widget.voiceLanguage,
    );
    if (!mounted) return;
    if (confirmed != true) {
      if (confirmed == false) {
        showMsg(context, 'Save cancelled. No customer was saved.');
      }
      return;
    }
    await save();
  }

  String _voiceSaveSummary() {
    final details = [
      if (val('Company / Client Name').isNotEmpty)
        'company ${val('Company / Client Name')}',
      if (val('Phone Number').isNotEmpty) 'phone ${val('Phone Number')}',
    ];
    return details.isEmpty
        ? 'Review customer details before saving'
        : 'Save customer. ${details.join(', ')}';
  }

  Future<void> _handleSavePress() async {
    if (_voiceSummarySpeaking) return;
    if (_reviewing && widget.voiceInitiated) {
      setState(() => _voiceSummarySpeaking = true);
      try {
        await speakVoiceSaveSummary(
          summary: _voiceSaveSummary(),
          language: widget.voiceLanguage,
        );
      } catch (error) {
        if (mounted) {
          showMsg(context, 'Could not read the details aloud: $error');
        }
      } finally {
        if (mounted) setState(() => _voiceSummarySpeaking = false);
      }
    }
    await save();
  }

  String val(String key) => fields[key]!.text.trim();

  // ---- smart calculations (only fill empty / auto fields, editable any time)
  void _calcLicenceExpiry() {
    final type = val('Licence Type').isEmpty ? 'Yearly' : val('Licence Type');
    final months = {'Monthly': 1, 'Quarterly': 3, 'Yearly': 12}[type];
    final start = DateTime.tryParse(val('Licence Start Date'));
    if (start == null || months == null) {
      setAuto(
        'Licence Expiry Date',
        '',
      ); // Lifetime / Custom: nothing to calculate
      return;
    }
    setAuto('Licence Expiry Date', isoDate(addMonths(start, months)));
  }

  void _calcAmcExpiry() {
    final start = DateTime.tryParse(val('AMC Start Date'));
    setAuto(
      'AMC Expiry Date',
      start == null ? '' : isoDate(addMonths(start, 12)),
    );
  }

  void _calcAmcStatus() {
    final exp = DateTime.tryParse(val('AMC Expiry Date'));
    if (exp == null) return;
    final today = DateTime.now();
    final expired = exp.isBefore(DateTime(today.year, today.month, today.day));
    setAuto('AMC Status', expired ? 'Expired' : 'Active');
  }

  /// Fills the form from a visiting card / quotation / invoice / pasted message.
  void applyAutofill(Map<String, dynamic> d, String fileName) {
    // dropdowns first, so the dates below are not recalculated over the values found
    final lt = pickOption(_s(d['licence_type']), [
      'Monthly',
      'Quarterly',
      'Yearly',
      'Lifetime',
      'Custom',
    ]);
    final st = pickOption(_s(d['status']), [
      'Active',
      'Inactive',
      'Lead',
      'On Hold',
    ]);
    // order matters: a later date overrides what an earlier date calculated
    const map = <String, String>{
      'company_name': 'Company / Client Name',
      'contact_person': 'Contact Person',
      'phone': 'Phone Number',
      'whatsapp': 'WhatsApp Number',
      'email': 'Email',
      'address': 'Address',
      'city': 'City',
      'gst_number': 'GST Number',
      'business_type': 'Business Type / Industry',
      'product': 'Product Purchased',
      'purchase_amount': 'Total Amount',
      'received_amount': 'Amount Received',
      'licence_number': 'Licence Key / Number',
      'covered_users': 'Covered Users / Systems',
      'referral_source': 'Referral Person',
      'lead_source': 'Lead Source',
      'demo_given_by': 'Demo Given By',
      'demo_date': 'Demo Date',
      'purchase_date': 'Purchase Date',
      'licence_start': 'Licence Start Date',
      'licence_expiry': 'Licence Expiry Date',
      'amc_start': 'AMC Start Date',
      'amc_expiry': 'AMC Expiry Date',
    };
    setState(() {
      _dirty = true;
      if (lt != null) setAuto('Licence Type', lt);
      if (st != null) setAuto('Client Status', st);
      map.forEach((key, label) => setAuto(label, _s(d[key])));
    });
  }

  Widget buildCustomerField(String name) {
    List<String>? options;
    String? preferred;
    if (name == 'Client Status') {
      options = const ['Active', 'Inactive', 'Lead', 'On Hold'];
      preferred = 'Active';
    } else if (name == 'AMC Status') {
      options = const ['Active', 'Expired', 'Not Started', 'Not Applicable'];
      preferred = 'Not Started';
    } else if (name == 'Licence Type') {
      options = const ['Monthly', 'Quarterly', 'Yearly', 'Lifetime', 'Custom'];
      preferred = 'Yearly';
    } else if (name == 'Priority') {
      options = const ['Low', 'Normal', 'High', 'Critical'];
      preferred = 'Normal';
    } else if (name == 'Follow-up Status') {
      options = const [
        'Pending',
        'Contacted',
        'Demo Scheduled',
        'Won',
        'Lost',
        'On Hold',
      ];
      preferred = 'Pending';
    } else if (name == 'Payment Mode') {
      options = const [
        'Cash',
        'Bank Transfer',
        'UPI',
        'Card',
        'Cheque',
        'Other',
      ];
      preferred = 'Other';
    } else if (name == 'Business Type / Industry') {
      options = const [
        'Technology',
        'Retail',
        'Manufacturing',
        'Healthcare',
        'Education',
        'Finance',
        'Hospitality',
        'Other',
      ];
      preferred = 'Other';
    }
    if (options != null) {
      final value = options.contains(val(name)) ? val(name) : preferred!;
      return dropdownField(
        name,
        value,
        options,
        (next) => setState(() {
          fields[name]!.text = next!;
          _dirty = true;
        }),
      );
    }
    return textField(
      fields[name]!,
      name,
      autoFilled: isAutoHighlighted(name),
      required: [
        'Client ID',
        'Company / Client Name',
        'Contact Person',
        'Phone Number',
      ].contains(name),
      maxLines: name == 'Address' || name == 'Notes' ? 3 : 1,
      date: isDateLabel(name),
      keyboardType:
          ['Total Amount', 'Amount Received', 'AMC Amount'].contains(name)
          ? const TextInputType.numberWithOptions(decimal: true)
          : name == 'Covered Users / Systems'
          ? TextInputType.number
          : [
              'Phone Number',
              'WhatsApp Number',
              'Alternate Phone',
            ].contains(name)
          ? TextInputType.phone
          : name == 'Pincode'
          ? TextInputType.number
          : name == 'Email'
          ? TextInputType.emailAddress
          : name == 'Website'
          ? TextInputType.url
          : null,
    );
  }

  Widget _reviewLine(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 138,
            child: Text(
              label,
              style: TextStyle(color: context.appPalette.textSecondary),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _reviewCard(String title, int section, List<Widget> rows) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: sectionTitle(title)),
              TextButton.icon(
                onPressed: () => setState(() {
                  _currentStep = section;
                  _reviewing = false;
                }),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            ],
          ),
          ...rows,
        ],
      ),
    ),
  );

  Widget _reviewContent() {
    final titles = groups.keys.toList();
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (widget.voiceInitiated)
          Card(
            child: ListTile(
              leading: const Icon(Icons.mic_none),
              title: const Text('Save by voice'),
              subtitle: const Text(
                'Hear the entered details, then say yes or no.',
              ),
              trailing: IconButton(
                tooltip: 'Confirm save by voice',
                onPressed: saving || _voiceSummarySpeaking
                    ? null
                    : _confirmVoiceSave,
                icon: const Icon(Icons.record_voice_over),
              ),
            ),
          ),
        Card(
          child: ListTile(
            leading: Icon(
              Icons.fact_check_outlined,
              color: context.appPalette.primary,
            ),
            title: Text('Review customer details'),
            subtitle: Text('Edit any section before saving.'),
          ),
        ),
        for (var i = 0; i < titles.length; i++)
          _reviewCard(titles[i], i, [
            for (final name in groups[titles[i]]!)
              _reviewLine(
                name,
                name == 'WhatsApp Consent'
                    ? (val(name) == 'true' ? 'Yes' : 'No')
                    : val(name),
              ),
            if (i == 0 && ApiService.isAdmin)
              _reviewLine(
                'Company PAN',
                companyPanController.text.trim().isNotEmpty
                    ? '****${companyPanController.text.trim().toUpperCase().substring(6)}'
                    : (existingCompanyPanLast4.isEmpty
                          ? ''
                          : '****$existingCompanyPanLast4'),
              ),
            if (i == 6)
              _reviewLine(
                'Balance (calculated)',
                ((double.tryParse(val('Total Amount')) ?? 0) -
                        (double.tryParse(val('Amount Received')) ?? 0))
                    .toStringAsFixed(2),
              ),
          ]),
      ],
    );
  }

  Widget _stepContent() {
    final title = groups.keys.elementAt(_currentStep);
    final labels = groups[title]!;
    return Column(
      children: [
        if (_currentStep == 0) ...[
          SmartAutofillCard(kind: 'customer', onResult: applyAutofill),
          const SizedBox(height: 12),
        ],
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionTitle(title),
                for (final name in labels)
                  if (name != 'WhatsApp Consent') buildCustomerField(name),
                if (_currentStep == 0 && ApiService.isAdmin) ...[
                  TextFormField(
                    controller: companyPanController,
                    obscureText: true,
                    maxLength: 10,
                    decoration: InputDecoration(
                      labelText: 'Company PAN · Admin only',
                      helperText: existingCompanyPanLast4.isEmpty
                          ? 'Stored encrypted; only the last 4 are shown.'
                          : 'Existing PAN ends in $existingCompanyPanLast4. Leave blank to keep it.',
                    ),
                    onChanged: (_) => setState(() => _dirty = true),
                  ),
                ],
                if (_currentStep == 6)
                  ListTile(
                    title: const Text('Calculated balance'),
                    subtitle: Text(
                      ((double.tryParse(val('Total Amount')) ?? 0) -
                              (double.tryParse(val('Amount Received')) ?? 0))
                          .toStringAsFixed(2),
                    ),
                  ),
                if (_currentStep == 7)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('WhatsApp consent'),
                    value: val('WhatsApp Consent') == 'true',
                    onChanged: (value) => setState(() {
                      fields['WhatsApp Consent']!.text = value.toString();
                      saveSessionDraft('customer', fields);
                      _dirty = true;
                    }),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> save() async {
    if (saving) return;
    if (!_reviewing) {
      final invalidFields = formKey.currentState!.validateGranularly();
      if (invalidFields.isNotEmpty) {
        setState(() => _validationAttempt++);
        final firstInvalid = invalidFields.first;
        final invalidContext = firstInvalid.context;
        final scrollDuration = MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && invalidContext.mounted) {
            Scrollable.ensureVisible(
              invalidContext,
              duration: scrollDuration,
              curve: Curves.easeOut,
            );
          }
        });
        return;
      }
      if (_currentStep == 0 &&
          ApiService.isAdmin &&
          companyPanController.text.trim().isNotEmpty &&
          !RegExp(
            r'^[A-Z]{5}\d{4}[A-Z]$',
          ).hasMatch(companyPanController.text.trim().toUpperCase())) {
        showMsg(context, 'Enter a valid company PAN.');
        return;
      }
      if (_currentStep == 0 && !isValidGst(val('GST Number'))) {
        showMsg(context, 'Enter a valid 15-character GST number.');
        return;
      }
      if (_currentStep == 1 &&
          (!isValidPhone(val('Phone Number')) ||
              !isValidPhone(val('WhatsApp Number')) ||
              !isValidPhone(val('Alternate Phone')) ||
              !isValidEmail(val('Email')))) {
        showMsg(context, 'Enter valid phone numbers and email address.');
        return;
      }
      if (_currentStep == 2 && !isValidPincode(val('Pincode'))) {
        showMsg(context, 'Enter a valid 6-digit pincode.');
        return;
      }
      if (_currentStep == 6) {
        final total = double.tryParse(val('Total Amount')) ?? 0;
        final received = double.tryParse(val('Amount Received')) ?? 0;
        if (received > total) {
          showMsg(context, 'Received amount cannot exceed total amount.');
          return;
        }
      }
      setState(() {
        if (_currentStep < groups.length - 1) {
          _currentStep++;
        } else {
          _reviewing = true;
        }
      });
      return;
    }

    final continueAfterDuplicateCheck = await _confirmDuplicates();
    if (!mounted || !continueAfterDuplicateCheck) return;
    final total = double.tryParse(val('Total Amount')) ?? 0;
    final received = double.tryParse(val('Amount Received')) ?? 0;
    if (received > total) {
      showMsg(context, 'Received amount cannot exceed total amount.');
      return;
    }

    final c = Customer(
      clientId: val('Client ID'),
      companyName: val('Company / Client Name'),
      contactPerson: val('Contact Person'),
      phone: val('Phone Number'),
      whatsapp: val('WhatsApp Number'),
      email: val('Email'),
      address: val('Address'),
      city: val('City'),
      gst: val('GST Number'),
      businessType: val('Business Type / Industry'),
      status: val('Client Status').isEmpty ? 'Active' : val('Client Status'),
      product: val('Product Purchased'),
      purchaseDate: val('Purchase Date'),
      totalAmount: val('Total Amount'),
      amountReceived: val('Amount Received'),
      licenceType: val('Licence Type').isEmpty ? 'Yearly' : val('Licence Type'),
      licenceNumber: val('Licence Key / Number'),
      licenceStart: val('Licence Start Date'),
      licenceExpiry: val('Licence Expiry Date'),
      coveredUsers: val('Covered Users / Systems'),
      amcStatus: val('AMC Status').isEmpty ? 'Not Started' : val('AMC Status'),
      amcStart: val('AMC Start Date'),
      amcExpiry: val('AMC Expiry Date'),
      referralPerson: val('Referral Person'),
      leadSource: val('Lead Source'),
      demoGivenBy: val('Demo Given By'),
      demoDate: val('Demo Date'),
      paymentDueDate: val('Payment Due Date'),
      nextFollowUpDate: val('Next Follow-up Date'),
      accountManager: val('Account Manager'),
      priority: val('Priority'),
      amcAmount: val('AMC Amount'),
      state: val('State'),
      pincode: val('Pincode'),
      website: val('Website'),
      contactDesignation: val('Contact Designation'),
      alternatePhone: val('Alternate Phone'),
      paymentMode: val('Payment Mode'),
      paymentTerms: val('Payment Terms'),
      followUpStatus: val('Follow-up Status'),
      notes: val('Notes'),
      whatsappConsent: val('WhatsApp Consent') == 'true',
    );

    setState(() => saving = true);
    try {
      final payload = c.toJson();
      if (ApiService.isAdmin && companyPanController.text.trim().isNotEmpty) {
        payload['company_pan'] = companyPanController.text.trim().toUpperCase();
      }
      final json = widget.customer == null
          ? await ApiService.addCustomer(payload)
          : await ApiService.updateCustomer(widget.customer!.dbId!, payload);
      if (!mounted) return;
      clearSessionDraft('customer');
      _dirty = false;
      final saved = Customer.fromJson(json);
      if (widget.customer != null) {
        saved.payments.addAll(widget.customer!.payments);
        saved.maintenance.addAll(widget.customer!.maintenance);
        saved.followUps.addAll(widget.customer!.followUps);
        saved.documents.addAll(widget.customer!.documents);
      }
      Navigator.pop(context, saved);
    } catch (err) {
      if (!mounted) return;
      setState(() => saving = false);
      showMsg(context, err.toString());
    }
  }

  Future<bool> _confirmDuplicates() async {
    final candidatePhones =
        [val('Phone Number'), val('WhatsApp Number'), val('Alternate Phone')]
            .map((value) => value.replaceAll(RegExp(r'\D'), ''))
            .where((value) => value.isNotEmpty)
            .toSet();
    final candidateEmails = [val('Email')]
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty)
        .toSet();
    try {
      final records = await ApiService.getCustomers();
      final duplicateLabels = <String>{};
      for (final raw in records) {
        final data = Map<String, dynamic>.from(raw as Map);
        if (widget.customer?.dbId != null &&
            data['id'] == widget.customer!.dbId) {
          continue;
        }
        final phones =
            [data['phone'], data['whatsapp'], data['alternate_phone']]
                .map((value) => '${value ?? ''}'.replaceAll(RegExp(r'\D'), ''))
                .where((value) => value.isNotEmpty);
        final emails = [data['email']]
            .map((value) => '${value ?? ''}'.trim().toLowerCase())
            .where((value) => value.isNotEmpty);
        if (phones.any(candidatePhones.contains)) duplicateLabels.add('phone');
        if (emails.any(candidateEmails.contains)) duplicateLabels.add('email');
      }
      if (!mounted) return false;
      if (duplicateLabels.isEmpty) return true;
      return await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Possible duplicate customer'),
              content: Text(
                'Another customer has the same ${duplicateLabels.join(' or ')}. Continue saving anyway?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Review'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Continue'),
                ),
              ],
            ),
          ) ??
          false;
    } catch (_) {
      if (mounted) {
        showMsg(
          context,
          'Could not check duplicates. Check the connection and retry.',
        );
      }
      return false;
    }
  }

  @override
  void dispose() {
    disposeAutoHighlight();
    for (final c in fields.values) {
      c.dispose();
    }
    companyPanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty && !saving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !_dirty) return;
        if (await confirmDiscardChanges(context) && context.mounted) {
          _dirty = false;
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          title: BrandLogoTitle(
            title: widget.customer == null ? 'Add Customer' : 'Edit Customer',
          ),
        ),
        bottomNavigationBar: stickySaveBar(
          context,
          saving: saving || _voiceSummarySpeaking,
          label: _reviewing
              ? (widget.customer == null ? 'Save customer' : 'Update customer')
              : _currentStep < groups.length - 1
              ? 'Next'
              : 'Review details',
          onPressed: _handleSavePress,
        ),
        body: AppBackground(
          child: ValidationShake(
            trigger: _validationAttempt,
            child: Form(
              key: formKey,
              onChanged: () {
                saveSessionDraft('customer', fields);
                setState(() => _dirty = true);
              },
              child: _reviewing
                  ? _reviewContent()
                  : ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        StepIndicator(
                          currentStep: _currentStep,
                          count: groups.length + 1,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Section ${_currentStep + 1} of ${groups.length}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 12),
                        _stepContent(),
                        if (_currentStep > 0)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: () => setState(() => _currentStep--),
                              icon: const Icon(Icons.arrow_back),
                              label: const Text('Back'),
                            ),
                          ),
                        const SizedBox(height: 24),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ==================================================
// CUSTOMER DETAILS
// ==================================================

class CustomerDetailsPage extends StatefulWidget {
  final Customer customer;
  final VoidCallback? onEdit;
  const CustomerDetailsPage({super.key, required this.customer, this.onEdit});

  @override
  State<CustomerDetailsPage> createState() => _CustomerDetailsPageState();
}

Future<void> _scheduleCustomerReminder(
  BuildContext context,
  Customer customer,
  String kind,
) async {
  if (customer.dbId == null) return;
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: now.add(const Duration(days: 1)),
    firstDate: now,
    lastDate: now.add(const Duration(days: 365)),
  );
  if (date == null || !context.mounted) return;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
  );
  if (time == null || !context.mounted) return;
  final runAt = DateTime(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  );
  if (runAt.isBefore(now)) {
    showMsg(context, 'Reminder time must be in the future.');
    return;
  }
  try {
    await ApiService.scheduleReminder(
      kind: kind,
      customerId: customer.dbId!,
      runAt: runAt,
    );
    if (kind == 'follow_up') {
      customer.nextFollowUpDate = isoDate(
        DateTime(date.year, date.month, date.day),
      );
    }
    if (context.mounted) {
      showSuccessMsg(context, 'Reminder scheduled.');
    }
  } catch (_) {
    if (context.mounted) {
      showMsg(context, 'Could not schedule the reminder.');
    }
  }
}

class _CustomerDetailsPageState extends State<CustomerDetailsPage> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    loadRecords();
  }

  Future<void> loadRecords() async {
    if (c.dbId == null) return;
    try {
      final rows = await ApiService.getRecords('customer', c.dbId!);
      if (!mounted) return;
      setState(() {
        c.payments.clear();
        c.maintenance.clear();
        c.followUps.clear();
        c.documents.clear();
        for (final r in rows) {
          final item = RecordItem.fromJson(r as Map<String, dynamic>);
          switch (r['category']) {
            case 'payments':
              c.payments.add(item);
            case 'maintenance':
              c.maintenance.add(item);
            case 'followUps':
              c.followUps.add(item);
            case 'documents':
              c.documents.add(item);
          }
        }
      });
    } catch (err) {
      if (mounted) {
        showMsg(context, 'Could not load customer details. Try again.');
      }
    }
  }

  final tabs = [
    'Overview',
    'Licence',
    'AMC',
    'Maintenance',
    'Payments',
    'Follow-ups',
    'Documents',
  ];

  Customer get c => widget.customer;

  Future<void> _scheduleReminder(String kind) async {
    await _scheduleCustomerReminder(context, c, kind);
    if (mounted) setState(() {});
  }

  Widget info(String title, List<MapEntry<String, String>> items) {
    final visibleItems = items
        .where((item) => item.value.trim().isNotEmpty)
        .toList();
    if (visibleItems.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sectionTitle(title),
            ...visibleItems.map(
              (e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        e.key,
                        style: TextStyle(
                          color: context.appPalette.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        e.value,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> addPartPayment(List<RecordItem> records) async {
    final amountController = TextEditingController();
    final dateController = TextEditingController(text: todayIso());
    final noteController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add part payment'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Payment amount',
                  prefixText: '₹ ',
                ),
              ),
              const SizedBox(height: 10),
              textField(
                dateController,
                'Payment Date',
                date: true,
                required: true,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != true) {
      amountController.dispose();
      dateController.dispose();
      noteController.dispose();
      return;
    }
    final amount = double.tryParse(amountController.text.trim());
    if (amount == null || amount <= 0) {
      amountController.dispose();
      dateController.dispose();
      noteController.dispose();
      if (mounted) showMsg(context, 'Enter a valid payment amount.');
      return;
    }
    if (amount > c.pending) {
      amountController.dispose();
      dateController.dispose();
      noteController.dispose();
      if (mounted) {
        showMsg(context, 'Payment amount cannot exceed the balance.');
      }
      return;
    }
    final text = jsonEncode({
      'type': 'payment',
      'amount': amount.toStringAsFixed(2),
      'date': dateController.text.trim(),
      'note': noteController.text.trim(),
    });
    amountController.dispose();
    dateController.dispose();
    noteController.dispose();
    if (c.dbId == null) return;
    try {
      final row = await ApiService.addRecord(
        'customer',
        c.dbId!,
        'payments',
        text,
      );
      if (!mounted) return;
      setState(() {
        records.add(RecordItem.fromJson(row));
        c.amountReceived = ((double.tryParse(c.amountReceived) ?? 0) + amount)
            .toStringAsFixed(2);
      });
      showSuccessMsg(context, 'Part payment recorded.');
    } catch (err) {
      if (mounted) showMsg(context, err.toString());
    }
  }

  void addRecord(String category, String title, List<RecordItem> records) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Enter details'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final text = controller.text.trim();
              Navigator.pop(d);
              if (text.isEmpty || c.dbId == null) return;
              try {
                final row = await ApiService.addRecord(
                  'customer',
                  c.dbId!,
                  category,
                  text,
                );
                if (mounted) {
                  setState(() => records.add(RecordItem.fromJson(row)));
                  showSuccessMsg(context, 'Record saved.');
                }
              } catch (err) {
                if (mounted) {
                  showMsg(context, 'Could not save this record. Try again.');
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> removeRecord(List<RecordItem> records, int index) async {
    final paymentAmount = _paymentRecordAmount(records[index].text);
    try {
      await ApiService.deleteRecord(records[index].id);
      if (mounted) {
        setState(() {
          records.removeAt(index);
          if (paymentAmount != null) {
            c.amountReceived =
                ((double.tryParse(c.amountReceived) ?? 0) - paymentAmount)
                    .clamp(0, double.infinity)
                    .toStringAsFixed(2);
          }
        });
        showSuccessMsg(context, 'Record deleted.');
      }
    } catch (err) {
      if (mounted) showMsg(context, 'Could not delete this record. Try again.');
    }
  }

  Widget recordList(String title, String category, List<RecordItem> records) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: sectionTitle(title)),
            FilledButton.icon(
              onPressed: () => category == 'payments'
                  ? addPartPayment(records)
                  : addRecord(category, 'Add $title', records),
              icon: const Icon(Icons.add),
              label: Text(category == 'payments' ? 'Part payment' : 'Add'),
            ),
          ],
        ),
        if (records.isEmpty)
          const AppEmpty(
            icon: Icons.folder_open,
            title: 'No Records',
            subtitle: 'Click Add to create a record.',
          )
        else
          ...List.generate(
            records.length,
            (i) => Card(
              child: ListTile(
                title: Text(
                  category == 'payments'
                      ? _paymentRecordLabel(records[i].text)
                      : records[i].text,
                ),
                trailing: IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: context.appPalette.danger,
                  ),
                  onPressed: () => removeRecord(records, i),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget content() {
    switch (tab) {
      case 0:
        return Column(
          children: [
            if (c.dbId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _scheduleReminder('follow_up'),
                        icon: const Icon(Icons.event_repeat_rounded),
                        label: const Text('Follow-up'),
                      ),
                    ),
                    if (c.pending > 0) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _scheduleReminder('payment'),
                          icon: const Icon(Icons.schedule_rounded),
                          label: const Text('Payment'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            info('Company', [
              MapEntry('Client ID', c.clientId),
              MapEntry('Company', c.companyName),
              MapEntry('Business Type', c.businessType),
              MapEntry('Website', c.website),
              MapEntry('GST', c.gst),
              MapEntry(
                'Company PAN',
                c.companyPanLast4.isEmpty ? '' : '****${c.companyPanLast4}',
              ),
              MapEntry('Status', c.status),
            ]),
            info('Contact Person', [
              MapEntry('Contact Person', c.contactPerson),
              MapEntry('Designation', c.contactDesignation),
              MapEntry('Phone', c.phone),
              MapEntry('WhatsApp', c.whatsapp),
              MapEntry('Alternate Phone', c.alternatePhone),
              MapEntry('Email', c.email),
            ]),
            info('Address', [
              MapEntry('Address', c.address),
              MapEntry('City', c.city),
              MapEntry('State', c.state),
              MapEntry('Pincode', c.pincode),
            ]),
            info('Source', [
              MapEntry('Lead Source', c.leadSource),
              MapEntry('Referral Person', c.referralPerson),
              MapEntry('Demo Date', c.demoDate),
              MapEntry('Demo Given By', c.demoGivenBy),
            ]),
            info('Product & Licence', [
              MapEntry('Product', c.product),
              MapEntry('Licence Type', c.licenceType),
              MapEntry('Licence Number', c.licenceNumber),
              MapEntry('Covered Users', c.coveredUsers),
              MapEntry('Purchase Date', c.purchaseDate),
              MapEntry('Licence Start', c.licenceStart),
              MapEntry('Licence Expiry', c.licenceExpiry),
            ]),
            info('AMC', [
              MapEntry('Status', c.amcStatus),
              MapEntry('Start Date', c.amcStart),
              MapEntry('Expiry Date', c.amcExpiry),
              MapEntry('AMC Amount', c.amcAmount),
            ]),
            info('Payment', [
              MapEntry(
                'Total',
                c.totalAmount.isEmpty ? '' : 'â‚¹${c.totalAmount}',
              ),
              MapEntry(
                'Received',
                c.amountReceived.isEmpty ? '' : 'â‚¹${c.amountReceived}',
              ),
              MapEntry(
                'Pending',
                c.totalAmount.isEmpty && c.amountReceived.isEmpty
                    ? ''
                    : 'â‚¹${c.pending.toStringAsFixed(2)}',
              ),
              MapEntry('Mode', c.paymentMode),
              MapEntry('Terms', c.paymentTerms),
              MapEntry('Payment Due Date', c.paymentDueDate),
            ]),
            info('Follow-up', [
              MapEntry('Status', c.followUpStatus),
              MapEntry('Next Follow-up Date', c.nextFollowUpDate),
              MapEntry('Account Manager', c.accountManager),
              MapEntry('Priority', c.priority),
              MapEntry('Notes', c.notes),
              MapEntry(
                'WhatsApp Consent',
                c.whatsappConsent == null
                    ? ''
                    : (c.whatsappConsent! ? 'Yes' : 'No'),
              ),
            ]),
            info('Purchase & Payment', [
              MapEntry('Product', c.product),
              MapEntry('Purchase Date', c.purchaseDate),
              MapEntry('Total', '₹${c.totalAmount}'),
              MapEntry('Received', '₹${c.amountReceived}'),
              MapEntry('Pending', '₹${c.pending.toStringAsFixed(2)}'),
              MapEntry('Payment Due Date', c.paymentDueDate),
              MapEntry('Next Follow-up Date', c.nextFollowUpDate),
              MapEntry('Account Manager', c.accountManager),
              MapEntry('Priority', c.priority),
            ]),
          ],
        );
      case 1:
        return info('Licence Details', [
          MapEntry('Type', c.licenceType),
          MapEntry('Licence Number', c.licenceNumber),
          MapEntry('Start Date', c.licenceStart),
          MapEntry('Expiry Date', c.licenceExpiry),
          MapEntry('Covered Users', c.coveredUsers),
        ]);
      case 2:
        return info('AMC Details', [
          MapEntry('Status', c.amcStatus),
          MapEntry('Start Date', c.amcStart),
          MapEntry('Expiry Date', c.amcExpiry),
          MapEntry('AMC Amount', c.amcAmount),
        ]);
      case 3:
        return recordList('Maintenance Records', 'maintenance', c.maintenance);
      case 4:
        return Column(
          children: [
            RichCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Payment ledger',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _LedgerMetric(
                          label: 'Total',
                          value: '₹${c.totalAmount}',
                          color: context.appPalette.primary,
                        ),
                      ),
                      Expanded(
                        child: _LedgerMetric(
                          label: 'Received',
                          value: '₹${c.amountReceived}',
                          color: context.appPalette.success,
                        ),
                      ),
                      Expanded(
                        child: _LedgerMetric(
                          label: 'Balance',
                          value: '₹${c.pending.toStringAsFixed(2)}',
                          color: c.pending > 0
                              ? context.appPalette.danger
                              : context.appPalette.success,
                        ),
                      ),
                    ],
                  ),
                  if (c.pending > 0 && c.paymentDueDate.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    StatusBadge(
                      label: _paymentDueLabel(c.paymentDueDate),
                      color: _paymentIsOverdue(c.paymentDueDate)
                          ? context.appPalette.danger
                          : context.appPalette.warning,
                      icon: Icons.schedule_rounded,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            recordList('Payment History', 'payments', c.payments),
          ],
        );
      case 5:
        return recordList('Follow-up Records', 'followUps', c.followUps);
      default:
        return recordList('Customer Documents', 'documents', c.documents);
    }
  }

  @override
  Widget build(BuildContext context) => ProfileDetailScaffold(
    title: c.companyName,
    subtitle: '${c.clientId} · ${c.contactPerson}',
    avatar: SizedBox(
      width: 58,
      height: 58,
      child: ClientStatusAvatar(customer: c, showLabel: false),
    ),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RenewalCountdown(customer: c),
        Align(
          alignment: Alignment.centerLeft,
          child: ContactActions(
            phone: c.phone,
            email: c.email,
            whatsapp: c.whatsapp,
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: List.generate(
              tabs.length,
              (index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(tabs[index]),
                  selected: tab == index,
                  onSelected: (_) => setState(() => tab = index),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        content(),
      ],
    ),
    secondaryLabel: c.whatsapp.trim().isNotEmpty ? 'WhatsApp' : 'Call',
    secondaryIcon: c.whatsapp.trim().isNotEmpty
        ? Icons.chat_outlined
        : Icons.call_outlined,
    onSecondary: c.whatsapp.trim().isEmpty && c.phone.trim().isEmpty
        ? null
        : () => openContact(
            context,
            c.whatsapp.trim().isNotEmpty
                ? Uri.parse(
                    'https://wa.me/${c.whatsapp.replaceAll(RegExp(r"[^0-9+]"), "")}',
                  )
                : Uri(scheme: 'tel', path: c.phone),
          ),
    primaryLabel: 'Edit',
    primaryIcon: Icons.edit_outlined,
    onPrimary:
        widget.onEdit ??
        () => Navigator.of(
          context,
        ).push(sharedAxisRoute(CustomerFormPage(customer: c))),
  );
}

// ==================================================
