part of '../main.dart';

// EXPIRY ALERTS
// ==================================================

class AlertTile extends StatelessWidget {
  final Map<String, dynamic> alert;
  const AlertTile({super.key, required this.alert});

  @override
  Widget build(BuildContext context) {
    final left = (alert['days_left'] as num?)?.toInt() ?? 9999;
    final expired = left < 0;
    final color = expired
        ? context.appPalette.danger
        : (left <= 7 ? context.appPalette.warning : context.appPalette.success);
    final statusIcon = expired
        ? Icons.error_outline
        : (left <= 7
              ? Icons.warning_amber_rounded
              : Icons.event_available_outlined);
    final when = expired
        ? 'Expired ${-left} day${-left == 1 ? '' : 's'} ago'
        : left == 0
        ? 'Expires today'
        : left <= 7
        ? 'Due this week · $left day${left == 1 ? '' : 's'} left'
        : 'Due later · $left days left';

    final expiry = alert['expiry_date']?.toString() ?? '';
    final dateParts = expiry.split('-');
    final day = dateParts.length == 3 ? dateParts[2] : '--';
    final monthIndex = dateParts.length == 3
        ? int.tryParse(dateParts[1])?.clamp(1, 12)
        : null;
    final month = monthIndex == null
        ? 'Date'
        : const [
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
          ][monthIndex - 1];
    final urgencyLabel = expired
        ? 'Expired'
        : left <= 7
        ? 'Urgent'
        : 'Upcoming';

    return RichCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 54,
            height: 58,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: .18)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  day,
                  style: TextStyle(
                    color: color,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  month,
                  style: TextStyle(
                    color: color,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${alert['company_name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: context.appPalette.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${alert['type']} · $when',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 13, color: color),
                      const SizedBox(width: 4),
                      Text(
                        urgencyLabel,
                        style: TextStyle(
                          color: color,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Send WhatsApp reminder',
            onPressed: () => openWhatsApp(context, alert),
            style: IconButton.styleFrom(
              backgroundColor: context.appPalette.success.withValues(
                alpha: .10,
              ),
              foregroundColor: context.appPalette.success,
            ),
            icon: const Icon(Icons.chat_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

class AlertsPage extends StatefulWidget {
  final List<Map<String, dynamic>> alerts;
  final List<Customer> customers;
  final Future<void> Function() onRefresh;
  final String initialType;

  const AlertsPage({
    super.key,
    required this.alerts,
    required this.customers,
    required this.onRefresh,
    this.initialType = 'All',
  });

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  String _urgency = 'All';
  late String _type;
  final Set<int> _pendingDeleteIds = {};

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final id = customer.dbId;
    if (id == null) return;
    final index = widget.customers.indexOf(customer);
    setState(() => _pendingDeleteIds.add(id));
    if (index >= 0) widget.customers.removeAt(index);
    var undone = false;
    final reason = await ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text('${customer.companyName} removed'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                undone = true;
                if (index >= 0 && !widget.customers.contains(customer)) {
                  widget.customers.insert(
                    index.clamp(0, widget.customers.length),
                    customer,
                  );
                }
                if (mounted) setState(() => _pendingDeleteIds.remove(id));
              },
            ),
          ),
        )
        .closed;
    if (undone || reason == SnackBarClosedReason.action) return;
    try {
      await ApiService.deleteCustomer(id);
      if (mounted) await widget.onRefresh();
    } catch (_) {
      if (mounted) {
        if (index >= 0 && !widget.customers.contains(customer)) {
          widget.customers.insert(
            index.clamp(0, widget.customers.length),
            customer,
          );
        }
        setState(() => _pendingDeleteIds.remove(id));
        await widget.onRefresh();
        if (!mounted) return;
        showMsg(context, 'Could not delete this client. It was restored.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleAlerts =
        widget.alerts.where((alert) {
          final id = (alert['customer_id'] as num?)?.toInt();
          if (id != null && _pendingDeleteIds.contains(id)) return false;
          final days = (alert['days_left'] as num?)?.toInt() ?? 9999;
          final matchesUrgency = switch (_urgency) {
            'Expired' => days < 0,
            'This week' => days >= 0 && days <= 7,
            'Later' => days > 7,
            _ => true,
          };
          return matchesUrgency && (_type == 'All' || alert['type'] == _type);
        }).toList()..sort(
          (a, b) => ((a['days_left'] as num?)?.toInt() ?? 9999).compareTo(
            (b['days_left'] as num?)?.toInt() ?? 9999,
          ),
        );

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          HeroHeader(
            title: 'Expiry alerts',
            subtitle: '${widget.alerts.length} licence and AMC alerts',
            avatar: CircleAvatar(
              radius: 25,
              backgroundColor: context.appPalette.primary.withValues(
                alpha: .14,
              ),
              child: Icon(
                Icons.notifications_outlined,
                color: context.appPalette.primary,
              ),
            ),
          ),
          SheetEntrance(
            child: RoundedSheet(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              child: widget.alerts.isEmpty
                  ? const SizedBox(
                      height: 320,
                      child: AppEmpty(
                        icon: Icons.verified_outlined,
                        title: 'No Expiry Alerts',
                        subtitle:
                            'No licence or AMC is expired or expiring in the next 30 days.',
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Urgency',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final filter in const [
                              'All',
                              'Expired',
                              'This week',
                              'Later',
                            ])
                              ChoiceChip(
                                label: Text(filter),
                                selected: _urgency == filter,
                                showCheckmark: false,
                                side: BorderSide(
                                  color: _urgency == filter
                                      ? context.appPalette.primary
                                      : context.appPalette.glassBorder,
                                ),
                                selectedColor: context.appPalette.primary
                                    .withValues(alpha: .14),
                                onSelected: (_) =>
                                    setState(() => _urgency = filter),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final type in const ['All', 'Licence', 'AMC'])
                              ChoiceChip(
                                label: Text(type),
                                selected: _type == type,
                                onSelected: (_) => setState(() => _type = type),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (visibleAlerts.isEmpty)
                          const BrandEmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No alerts in this filter',
                            message:
                                'Choose another alert type to see results.',
                          )
                        else ...[
                          sectionTitle(
                            'Expiry alerts (${visibleAlerts.length})',
                          ),
                          ...visibleAlerts.map((alert) {
                            final id = (alert['customer_id'] as num?)?.toInt();
                            Customer? customer;
                            for (final item in widget.customers) {
                              if (item.dbId == id) {
                                customer = item;
                                break;
                              }
                            }
                            return GlassEntrance(
                              key: ValueKey(
                                'alert-${alert['company_name']}-${alert['type']}-${alert['expiry_date']}',
                              ),
                              duration: const Duration(milliseconds: 240),
                              child: Slidable(
                                key: ValueKey(
                                  'alert-actions-$id-${alert['type']}',
                                ),
                                startActionPane: ActionPane(
                                  motion: const DrawerMotion(),
                                  children: [
                                    if ('${alert['phone'] ?? ''}'
                                        .trim()
                                        .isNotEmpty)
                                      SlidableAction(
                                        onPressed: (_) => openContact(
                                          context,
                                          Uri(
                                            scheme: 'tel',
                                            path: '${alert['phone']}',
                                          ),
                                        ),
                                        backgroundColor:
                                            context.appPalette.primary,
                                        foregroundColor: Colors.white,
                                        icon: Icons.call_outlined,
                                        label: 'Call',
                                      ),
                                    SlidableAction(
                                      onPressed: (_) =>
                                          openWhatsApp(context, alert),
                                      backgroundColor:
                                          context.appPalette.success,
                                      foregroundColor: Colors.white,
                                      icon: Icons.chat_outlined,
                                      label: 'WhatsApp',
                                    ),
                                  ],
                                ),
                                endActionPane: ActionPane(
                                  motion: const DrawerMotion(),
                                  children: [
                                    if (customer != null)
                                      SlidableAction(
                                        onPressed: (_) async {
                                          final edited =
                                              await Navigator.push<Customer>(
                                                context,
                                                sharedAxisRoute(
                                                  CustomerFormPage(
                                                    customer: customer,
                                                  ),
                                                ),
                                              );
                                          if (edited != null &&
                                              context.mounted) {
                                            await widget.onRefresh();
                                          }
                                        },
                                        backgroundColor:
                                            context.appPalette.primary,
                                        foregroundColor: Colors.white,
                                        icon: Icons.edit_outlined,
                                        label: 'Edit',
                                      ),
                                    if (customer != null)
                                      SlidableAction(
                                        onPressed: (_) =>
                                            _deleteCustomer(customer!),
                                        backgroundColor:
                                            context.appPalette.danger,
                                        foregroundColor: Colors.white,
                                        icon: Icons.delete_outline,
                                        label: 'Delete',
                                      ),
                                  ],
                                ),
                                child: AlertTile(alert: alert),
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
