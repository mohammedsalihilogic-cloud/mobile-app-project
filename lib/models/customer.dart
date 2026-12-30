part of '../main.dart';

// CUSTOMER MODEL
// ==================================================

class Customer {
  String clientId, companyName, contactPerson, phone, whatsapp, email;
  String address, city, gst, businessType, status, product, purchaseDate;
  String totalAmount, amountReceived, licenceType, licenceNumber;
  String licenceStart, licenceExpiry, coveredUsers, amcStatus;
  String amcStart, amcExpiry, referralPerson, leadSource, demoGivenBy, demoDate;
  String paymentDueDate, nextFollowUpDate, accountManager, priority, amcAmount;
  String state, pincode, website, companyPanLast4, contactDesignation;
  String alternatePhone, paymentMode, paymentTerms, followUpStatus, notes;
  bool? whatsappConsent;

  int? dbId;
  List<RecordItem> payments = [];
  List<RecordItem> maintenance = [];
  List<RecordItem> followUps = [];
  List<RecordItem> documents = [];

  Customer({
    required this.clientId,
    required this.companyName,
    required this.contactPerson,
    required this.phone,
    required this.whatsapp,
    required this.email,
    required this.address,
    required this.city,
    required this.gst,
    required this.businessType,
    required this.status,
    required this.product,
    required this.purchaseDate,
    required this.totalAmount,
    required this.amountReceived,
    required this.licenceType,
    required this.licenceNumber,
    required this.licenceStart,
    required this.licenceExpiry,
    required this.coveredUsers,
    required this.amcStatus,
    required this.amcStart,
    required this.amcExpiry,
    required this.referralPerson,
    required this.leadSource,
    required this.demoGivenBy,
    required this.demoDate,
    this.paymentDueDate = '',
    this.nextFollowUpDate = '',
    this.accountManager = '',
    this.priority = '',
    this.amcAmount = '',
    this.state = '',
    this.pincode = '',
    this.website = '',
    this.companyPanLast4 = '',
    this.contactDesignation = '',
    this.alternatePhone = '',
    this.paymentMode = '',
    this.paymentTerms = '',
    this.followUpStatus = '',
    this.notes = '',
    this.whatsappConsent,
  });

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
    clientId: _s(j['client_code']),
    companyName: _s(j['company_name']),
    contactPerson: _s(j['contact_person']),
    phone: _s(j['phone']),
    whatsapp: _s(j['whatsapp']),
    email: _s(j['email']),
    address: _s(j['address']),
    city: _s(j['city']),
    gst: _s(j['gst_number']),
    businessType: _s(j['business_type']),
    status: _s(j['status']),
    product: _s(j['product']),
    purchaseDate: _s(j['purchase_date']),
    totalAmount: _s(j['purchase_amount']),
    amountReceived: _s(j['received_amount']),
    licenceType: _s(j['licence_type']),
    licenceNumber: _s(j['licence_number']),
    licenceStart: _s(j['licence_start']),
    licenceExpiry: _s(j['licence_expiry']),
    coveredUsers: _s(j['covered_users']),
    amcStatus: _s(j['amc_status']),
    amcStart: _s(j['amc_start']),
    amcExpiry: _s(j['amc_expiry']),
    referralPerson: _s(j['referral_source']),
    leadSource: _s(j['lead_source']),
    demoGivenBy: _s(j['demo_given_by']),
    demoDate: _s(j['demo_date']),
    paymentDueDate: _s(j['payment_due_date']),
    nextFollowUpDate: _s(j['next_follow_up_date']),
    accountManager: _s(j['account_manager']),
    priority: _s(j['priority']),
    amcAmount: _s(j['amc_amount']),
    state: _s(j['state']),
    pincode: _s(j['pincode']),
    website: _s(j['website']),
    companyPanLast4: _s(j['company_pan_last4']),
    contactDesignation: _s(j['contact_designation']),
    alternatePhone: _s(j['alternate_phone']),
    paymentMode: _s(j['payment_mode']),
    paymentTerms: _s(j['payment_terms']),
    followUpStatus: _s(j['follow_up_status']),
    notes: _s(j['notes']),
    whatsappConsent: _nullableBool(j['whatsapp_consent']),
  )..dbId = j['id'] as int?;

  Map<String, dynamic> toJson() => {
    'client_code': clientId,
    'company_name': companyName,
    'contact_person': contactPerson,
    'phone': phone,
    'whatsapp': whatsapp,
    'email': email,
    'address': address,
    'city': city,
    'gst_number': gst,
    'business_type': businessType,
    'status': status,
    'product': product,
    'purchase_date': _n(purchaseDate),
    'purchase_amount': _n(totalAmount),
    'received_amount': _n(amountReceived),
    'licence_type': licenceType,
    'licence_number': licenceNumber,
    'licence_start': _n(licenceStart),
    'licence_expiry': _n(licenceExpiry),
    'covered_users': _int(coveredUsers),
    'amc_status': amcStatus,
    'amc_start': _n(amcStart),
    'amc_expiry': _n(amcExpiry),
    'referral_source': referralPerson,
    'lead_source': leadSource,
    'demo_given_by': demoGivenBy,
    'demo_date': _n(demoDate),
    'payment_due_date': _n(paymentDueDate),
    'next_follow_up_date': _n(nextFollowUpDate),
    'account_manager': _n(accountManager),
    'priority': _n(priority),
    'amc_amount': _n(amcAmount),
    'state': _n(state),
    'pincode': _n(pincode),
    'website': _n(website),
    'contact_designation': _n(contactDesignation),
    'alternate_phone': _n(alternatePhone),
    'payment_mode': _n(paymentMode),
    'payment_terms': _n(paymentTerms),
    'follow_up_status': _n(followUpStatus),
    'notes': _n(notes),
    'whatsapp_consent': whatsappConsent,
  };

  double get pending {
    final balance =
        (double.tryParse(totalAmount) ?? 0) -
        (double.tryParse(amountReceived) ?? 0);
    return balance < 0 ? 0 : balance;
  }
}

// ==================================================
