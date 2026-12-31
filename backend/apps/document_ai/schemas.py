def _nullable_string():
    return {'type': ['string', 'null']}


def _object_schema(properties):
    return {
        'type': 'object',
        'properties': properties,
        'required': list(properties),
        'additionalProperties': False,
    }


VISITING_CARD_SCHEMA = _object_schema({
    field: _nullable_string()
    for field in (
        'company_name', 'contact_person', 'job_title', 'phone', 'whatsapp',
        'email', 'website', 'address', 'city',
    )
})

INVOICE_SCHEMA = _object_schema({
    'invoice_number': _nullable_string(),
    'invoice_date': _nullable_string(),
    'due_date': _nullable_string(),
    'vendor_name': _nullable_string(),
    'vendor_gst_number': _nullable_string(),
    'customer_name': _nullable_string(),
    'customer_gst_number': _nullable_string(),
    'items': {
        'type': 'array',
        'items': _object_schema({
            'description': _nullable_string(),
            'quantity': _nullable_string(),
            'unit_price': _nullable_string(),
            'total': _nullable_string(),
        }),
    },
    'subtotal': _nullable_string(),
    'tax': _nullable_string(),
    'total': _nullable_string(),
    'currency': _nullable_string(),
})

RESUME_SCHEMA = _object_schema({
    'full_name': _nullable_string(),
    'phone': _nullable_string(),
    'email': _nullable_string(),
    'address': _nullable_string(),
    'college': _nullable_string(),
    'department': _nullable_string(),
    'highest_qualification': _nullable_string(),
    'passed_out_year': _nullable_string(),
    'job_role': _nullable_string(),
    'experience': _nullable_string(),
    'domain': _nullable_string(),
    'summary': _nullable_string(),
    'education': {'type': 'array', 'items': {'type': 'string'}},
    'skills': {
        'type': 'array',
        'items': _object_schema({
            'name': {'type': 'string'},
            'level': {'type': 'string', 'enum': ['Low', 'Medium', 'Excellent']},
        }),
    },
})

ID_DOCUMENT_SCHEMA = _object_schema({
    'document_type': _nullable_string(),
    'full_name': _nullable_string(),
    'date_of_birth': _nullable_string(),
    'address': _nullable_string(),
    'expiry_date': _nullable_string(),
})

GENERIC_SCHEMA = _object_schema({
    'title': _nullable_string(),
    'document_date': _nullable_string(),
    'summary': _nullable_string(),
    'key_information': {'type': 'array', 'items': {'type': 'string'}},
})

DOCUMENT_SCHEMAS = {
    'visiting_card': (
        VISITING_CARD_SCHEMA,
        'Extract contact and company details from this visiting card. '
        'Copy email addresses and phone numbers exactly as printed. '
        'Return null for fields that are absent or unclear; do not infer or correct values.',
    ),
    'invoice': (
        INVOICE_SCHEMA,
        'Extract invoice header, parties, line items, and totals. Preserve dates '
        'as printed and return null for missing scalar values.',
    ),
    'resume': (
        RESUME_SCHEMA,
        'Extract personal, education, experience, and skill details from this resume. '
        'Copy email addresses and phone numbers exactly as printed. '
        'Return null or an empty list for missing or unclear facts; do not infer or correct values.',
    ),
    'id_document': (
        ID_DOCUMENT_SCHEMA,
        'Extract only the identity document fields defined by the schema. '
        'Preserve dates exactly as printed. Return null for missing or ambiguous dates; '
        'do not infer, normalize, or reformat identity values.',
    ),
    'generic': (
        GENERIC_SCHEMA,
        'Summarize this document and extract its explicitly stated key information.',
    ),
}
