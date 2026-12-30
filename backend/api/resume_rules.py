"""Free auto-fill parser - no AI, no API key. Uses simple text rules.

parse(text, kind) -> dict with the same keys the AI version returns.
kind = employee | intern | customer.
Works best on normal text (PDF with selectable text, DOCX, TXT, pasted WhatsApp / notes).
normalize(kind, data) cleans the result (also used for the AI answer).
"""
import calendar
import re
from datetime import date

SKILLS = [
    'Python', 'Django', 'Flask', 'FastAPI', 'Java', 'Spring Boot', 'Kotlin', 'Swift',
    'Flutter', 'Dart', 'React', 'React Native', 'Angular', 'Vue', 'Node.js', 'Express',
    'JavaScript', 'TypeScript', 'HTML', 'CSS', 'Bootstrap', 'Tailwind', 'PHP', 'Laravel',
    'C', 'C++', 'C#', '.NET', 'ASP.NET', 'SQL', 'MySQL', 'PostgreSQL', 'MongoDB',
    'SQLite', 'SQL Server', 'Firebase', 'Git', 'GitHub', 'Docker', 'AWS', 'Azure',
    'Linux', 'REST API', 'Machine Learning', 'Deep Learning', 'Pandas', 'NumPy',
    'Power BI', 'Excel', 'Tableau', 'Figma', 'Photoshop', 'Selenium', 'Testing',
    'Android', 'iOS', 'WordPress', 'SEO', 'Digital Marketing', 'Tally',
]

DEGREES = [  # highest first
    ('Ph.D', r'(?<![a-z])ph\.?\s?d'), ('M.Tech', r'(?<![a-z])m\.?\s?tech'), ('M.E', r'(?<![a-z])m\.?e\b'),
    ('MCA', r'\bmca\b'), ('MBA', r'\bmba\b'), ('M.Sc', r'(?<![a-z])m\.?\s?sc\b'),
    ('M.Com', r'(?<![a-z])m\.?\s?com\b'), ('B.Tech', r'(?<![a-z])b\.?\s?tech'), ('B.E', r'(?<![a-z])b\.?e\b'),
    ('BCA', r'\bbca\b'), ('B.Sc', r'(?<![a-z])b\.?\s?sc\b'), ('B.Com', r'(?<![a-z])b\.?\s?com\b'),
    ('BBA', r'\bbba\b'), ('Diploma', r'diploma'),
]

DEPARTMENTS = [
    ('Computer Science', r'computer science|\bcse\b'),
    ('Information Technology', r'information technology|\bit\b(?= (department|dept|branch))'),
    ('Electronics & Communication', r'electronics (and|&) communication|\bece\b'),
    ('Electrical & Electronics', r'electrical (and|&) electronics|\beee\b'),
    ('Mechanical', r'mechanical'), ('Civil', r'\bcivil\b'),
    ('Artificial Intelligence', r'artificial intelligence|\bai ?& ?ds\b|data science'),
]

ROLES = [
    'Flutter Developer', 'Android Developer', 'Python Developer', 'Django Developer',
    'Java Developer', 'Full Stack Developer', 'Web Developer', 'Frontend Developer',
    'Backend Developer', 'Software Engineer', 'Software Developer', 'Data Analyst',
    'UI/UX Designer', 'Software Tester', 'QA Engineer', 'Network Engineer',
]

DOMAINS = [
    ('Flutter Development', ['Flutter', 'Dart']),
    ('Python / Django', ['Python', 'Django', 'Flask']),
    ('Java Development', ['Java', 'Spring Boot']),
    ('Web Development', ['React', 'HTML', 'CSS', 'JavaScript', 'Angular', 'PHP']),
    ('.NET Development', ['.NET', 'ASP.NET', 'C#']),
    ('Data Science', ['Machine Learning', 'Pandas', 'NumPy', 'Power BI']),
]


def _lines(text):
    return [re.sub(r'\s+', ' ', l).strip() for l in text.splitlines() if l.strip()]


def _name(lines):
    bad = re.compile(r'resume|curriculum|vitae|email|e-mail|phone|mobile|address|'
                     r'objective|profile|contact|@|\d', re.I)
    for l in lines[:10]:
        words = l.replace(',', ' ').split()
        if 1 <= len(words) <= 4 and not bad.search(l) and all(re.fullmatch(r"[A-Za-z.\-']+", w) for w in words):
            return l.title() if l.isupper() else l
    return ''


def _phone(text):
    t = re.sub(r'[\s\-().]', '', text)
    m = re.search(r'(?<!\d)(?:\+?91|0)?([6-9]\d{9})(?!\d)', t)
    return m.group(1) if m else ''


def _dob(text):
    m = re.search(r'(?:dob|date of birth|birth date)\W{0,6}(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})', text, re.I)
    if m:
        d, mo, y = map(int, m.groups())
        if 1 <= d <= 31 and 1 <= mo <= 12:
            return f'{y:04d}-{mo:02d}-{d:02d}'
    return ''


def _gender(text):
    m = re.search(r'gender\W{0,4}(male|female|other)', text, re.I)
    if m:
        return m.group(1).capitalize()
    if re.search(r'\bfemale\b', text, re.I):
        return 'Female'
    if re.search(r'\bmale\b', text, re.I):
        return 'Male'
    return ''


def _address(lines):
    for i, l in enumerate(lines):
        m = re.match(r'(?:permanent |communication |present )?address\s*[:\-]?\s*(.*)', l, re.I)
        if m:
            parts = [m.group(1)] if m.group(1) else []
            for nxt in lines[i + 1:i + 3]:
                if re.match(r'^[A-Za-z /]{2,25}\s*:', nxt) or nxt.isupper():
                    break          # next label such as "Gender:" or a heading
                if len(nxt) < 80:
                    parts.append(nxt)
            return ', '.join(p for p in parts if p).strip(' ,')
    return ''


def _education(lines):
    edu = [l for l in lines if re.search(r'college|university|institute|school of|engineering', l, re.I)]
    college = ''
    for l in edu:
        if len(l) <= 120:
            pieces = re.split(r',|\s[-|–]\s', l)
            hit = [x.strip() for x in pieces if re.search(r'college|university|institute|school of', x, re.I)]
            college = hit[0] if hit else l
            break
    low_lines = [l.lower() for l in lines]
    qual = ''
    for label, pat in DEGREES:
        if any(re.search(pat, l) for l in low_lines):
            qual = label
            break
    year = ''
    limit = date.today().year + 4
    ys = []
    for l in lines:
        if re.search(r'college|university|institute|b\.?e\b|b\.?tech|bca|mca|b\.?sc|m\.?sc|mba|diploma|degree|graduat', l, re.I):
            ys += [int(y) for y in re.findall(r'(?<!\d)(20\d{2}|19\d{2})(?!\d)', l) if int(y) <= limit]
    if ys:
        year = str(max(ys))
    return college.strip(), qual, year


def _department(text):
    low = text.lower()
    for label, pat in DEPARTMENTS:
        if re.search(pat, low):
            return label
    return ''


def _experience(text):
    if re.search(r'\bfresher\b', text, re.I):
        return 'Fresher'
    m = re.search(r'(\d+(?:\.\d+)?)\s*\+?\s*(?:years?|yrs?)\b[^.\n]{0,25}experience|experience[^.\n]{0,25}?(\d+(?:\.\d+)?)\s*\+?\s*(?:years?|yrs?)', text, re.I)
    if m:
        n = m.group(1) or m.group(2)
        return f'{n} years'
    return ''


def _skills(text):
    found = []
    for s in SKILLS:
        pat = r'(?<![A-Za-z0-9+#.])' + re.escape(s) + r'(?![A-Za-z0-9+#])'
        if re.search(pat, text, re.I if len(s) > 2 else 0):
            found.append(s)
    return found[:12]


def parse(text, kind='employee', notes=False):
    """notes=True means the text was typed/pasted by the user (WhatsApp / notes),
    so project, mentor, duration and joining date are also looked for."""
    if kind == 'customer':
        return parse_customer(text)
    lines = _lines(text)
    segs = _segments(text)
    college, qual, year = _education(lines)
    email = (re.search(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+', text) or [''])[0]
    phone = _phone(text)
    skills = _skills(text)
    out = {
        'name': _val(segs, r'(?:candidate|employee|intern|student|full)?\s*name', 50) or _name(lines),
        'phone': _phone(_val(segs, r'(?:mobile|phone|contact)(?:\s*(?:no|number))?', 20)) or phone,
        'email': email,
        'address': _address(lines),
        'college': _val(segs, r'college(?:\s*name)?|university|institution', 80) or college,
        'passed_out_year': (re.search(r'(?:19|20)\d{2}', _val(
            segs, r'passed\s*out(?:\s*year)?|year\s*of\s*passing|graduation\s*year|batch', 12)) or [year])[0],
        'qualification': _val(segs, r'(?:highest\s*)?qualification|degree', 40) or qual,
    }
    if kind == 'intern':
        out['whatsapp'] = _phone(_val(segs, r'whats\s*app(?:\s*(?:no|number))?', 20)) or phone
        out['department'] = _val(segs, r'department|dept|branch|course', 50) or _department(text)
        domain = ''
        for label, keys in DOMAINS:
            if any(k in skills for k in keys):
                domain = label
                break
        out['domain'] = _val(segs, r'(?:internship\s*)?domain', 50) or domain
        out.update({'joining_date': '', 'duration': '', 'end_date': '', 'mentor': '', 'project_name': ''})
    else:
        role = ''
        for r in ROLES:
            if re.search(re.escape(r), text, re.I):
                role = r
                break
        out.update({
            'job_role': _val(segs, r'(?:job\s*)?(?:role|designation|position|title)', 50) or role,
            'experience': _experience(text),
            'date_of_birth': _dob(text) or _date_after(
                text, r'dob|date\s*of\s*birth|birth\s*date|born(?:\s*on)?'),
            'gender': _gender(text),
            'joining_date': '',
        })
    if notes:
        out['joining_date'] = _date_after(
            text, r'date\s*of\s*joining|joining(?:\s*date)?|joined(?:\s*on)?|doj|'
                  r'start(?:ing)?(?:\s*date)?|starts?\s*on')
        if kind == 'intern':
            out['end_date'] = _date_after(
                text, r'end(?:ing)?(?:\s*date)?|completion|completes?|ends?\s*on|last\s*day')
            m = re.search(r'(\d+(?:\.\d+)?)\s*(months?|weeks?|days?|yrs?|years?)', text, re.I)
            dur = _val(segs, r'duration|period', 30)
            out['duration'] = dur or (f'{m.group(1)} {m.group(2).lower()}' if m else '')
            out['mentor'] = _val(segs, r'mentor|guide|supervisor|reporting\s*to', 50)
            out['project_name'] = _val(segs, r'project(?:\s*(?:name|title))?', 100)
    out['skills'] = [{'name': s, 'level': 'Medium'} for s in skills]
    return out


# ============================================================================
# Shared helpers: segments, labelled values, dates, money
# ============================================================================
MONTHS = {m.lower(): i for i, m in enumerate(calendar.month_abbr) if m}
MONTHS.update({m.lower(): i for i, m in enumerate(calendar.month_name) if m})
MONTHS['sept'] = 9

_NUM_DATE = r'\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}|\d{4}[/\-.]\d{1,2}[/\-.]\d{1,2}'
_TXT_DATE = (r'\d{1,2}(?:st|nd|rd|th)?[\s\-]+[A-Za-z]{3,9}\.?[\s\-,]+\d{2,4}'
             r'|[A-Za-z]{3,9}\.?\s+\d{1,2}(?:st|nd|rd|th)?,?\s+\d{4}')
DATE_PAT = '(' + _NUM_DATE + '|' + _TXT_DATE + ')'


def _segments(text):
    """Lines, further split at ';', '|' and at ', Label:' so one-line notes work."""
    segs = []
    for line in re.split(r'[\r\n]+|;|\s\|\s', text):
        for part in re.split(r',\s*(?=[A-Za-z][A-Za-z /.]{1,28}\s*[:=]\s*\S)', line):
            part = re.sub(r'\s+', ' ', part).strip()
            if part:
                segs.append(part)
    return segs


def _val(segs, label_pat, maxlen=60):
    """Value after 'Label: value' (also 'Label - value' / 'Label = value')."""
    pat = re.compile(r'(?:^|\b)(?:' + label_pat + r')\s*[:=\-\u2013]\s*([^\n]{2,%d})' % maxlen, re.I)
    for s in segs:
        m = pat.search(s)
        if m:
            v = m.group(1).strip(' .,-')
            if v:
                return v
    return ''


def to_iso(value):
    """Any common date text -> YYYY-MM-DD, or '' when it is not a real date."""
    s = re.sub(r'\s+', ' ', str(value or '').replace(',', ' ')).strip()
    if not s:
        return ''
    y = mo = d = None
    m = re.fullmatch(r'(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})', s)
    if m:
        y, mo, d = map(int, m.groups())
    else:
        m = re.fullmatch(r'(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})', s)
        if m:
            d, mo, y = map(int, m.groups())
        else:
            m = re.fullmatch(r'(\d{1,2})(?:st|nd|rd|th)?[\s\-]+([A-Za-z]{3,9})\.?[\s\-]+(\d{2,4})', s)
            if m:
                d, mo, y = int(m.group(1)), MONTHS.get(m.group(2).lower()), int(m.group(3))
            else:
                m = re.fullmatch(r'([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?\s+(\d{4})', s)
                if m:
                    mo, d, y = MONTHS.get(m.group(1).lower()), int(m.group(2)), int(m.group(3))
    if not (y and mo and d):
        return ''
    if y < 100:
        y += 2000
    try:
        return date(y, mo, d).isoformat()
    except ValueError:
        return ''


def _date_after(text, label_pat):
    m = re.search(r'(?:' + label_pat + r')(?:\s*date)?(?:\s+(?:is|on|as))?\s*[:=\-\u2013]?\s*' + DATE_PAT,
                  text, re.I)
    return to_iso(m.group(1)) if m else ''


def _money(raw):
    s = re.sub(r'[^\d.]', '', raw or '').strip('.')
    if s.count('.') > 1:
        return ''
    return s


def _mobiles(text):
    """All 10-digit Indian mobile numbers in the text (first one first)."""
    found = []
    for m in re.finditer(r'(?<!\d)(?:\+?91[\s\-]?|0)?([6-9]\d{4}[\s\-]?\d{5})(?!\d)', text):
        n = re.sub(r'\D', '', m.group(1))
        if n not in found:
            found.append(n)
    return found


# ============================================================================
# Customer parser (visiting card / quotation / invoice / WhatsApp or email text)
# ============================================================================
CITIES = [
    'Chennai', 'Madurai', 'Coimbatore', 'Tiruchirappalli', 'Trichy', 'Salem', 'Tirunelveli',
    'Erode', 'Tiruppur', 'Vellore', 'Thanjavur', 'Dindigul', 'Karur', 'Thoothukudi', 'Tuticorin',
    'Nagercoil', 'Kanyakumari', 'Hosur', 'Sivakasi', 'Virudhunagar', 'Theni', 'Ramanathapuram',
    'Pudukkottai', 'Namakkal', 'Kumbakonam', 'Cuddalore', 'Puducherry', 'Pondicherry',
    'Bengaluru', 'Bangalore', 'Hyderabad', 'Mumbai', 'Pune', 'Delhi', 'Kochi', 'Cochin',
    'Thiruvananthapuram', 'Trivandrum', 'Kolkata', 'Ahmedabad',
]
STATES = {'tamil nadu', 'tamilnadu', 'kerala', 'karnataka', 'andhra pradesh', 'telangana',
          'maharashtra', 'india', 'gujarat', 'west bengal', 'delhi'}

BUSINESS = [
    ('Hotel / Restaurant', r'hotel|restaurant|resort|bakery|caterer|canteen|sweets'),
    ('Pharmacy / Medical', r'pharma|medical|clinic|hospital|diagnostic|dental'),
    ('Education', r'school|college|institute|academy|university|tutorial'),
    ('Agro / Dairy', r'agro|dairy|farm|seeds?\b|fertili[sz]er|feeds?\b|poultry'),
    ('Manufacturing', r'manufactur|industries|industrial|\bmills?\b|foundry|engineering works|fabricat'),
    ('Wholesale / Distribution', r'wholesale|distribut|traders?\b|agenc(?:y|ies)|dealers?\b'),
    ('Retail / Supermarket', r'supermarket|super market|retail|stores?\b|\bmart\b|textiles?|jewell?ery|garments|fashion|mobiles?\b'),
    ('Construction', r'construction|builders?\b|infra|developers?\b'),
    ('IT / Services', r'software|technolog|solutions|infotech|systems|consult'),
]

LEAD_SOURCES = [
    ('Instagram', r'instagram|insta\b'), ('Facebook', r'facebook'), ('Google', r'google'),
    ('Website', r'website|web site'), ('JustDial', r'justdial|just dial'),
    ('IndiaMART', r'indiamart'), ('Walk-in', r'walk[\s\-]?in'), ('Cold Call', r'cold call'),
    ('Expo / Event', r'\bexpo\b|exhibition'),
]

COMPANY_WORDS = (r'pvt|private|ltd|limited|llp|industries|enterprises?|traders?|agenc(?:y|ies)|'
                 r'solutions|technologies|systems|stores?|mart|foods?|textiles?|hospital|hotel|'
                 r'school|college|associates|& co|and co|company|corporation|motors|electricals|'
                 r'agro|dairy|supermarket|jewell?ers|pharma|clinic|brothers|bros')


def _company(segs, lines):
    v = _val(segs, r'(?:company|client|firm|organi[sz]ation|business|customer|shop|party)(?:\s*name)?', 80)
    if v:
        return v
    for l in lines[:25]:
        if len(l) <= 80 and re.search(r'\b(?:' + COMPANY_WORDS + r')\b', l, re.I) \
                and not re.search(r'@|www\.|http|gst|invoice|quotation|bill to|dear', l, re.I) \
                and len(re.findall(r'\d', l)) < 4:
            return l.strip(' :-')
    return ''


def _contact_person(segs, text):
    v = _val(segs, r'contact\s*person|contact\s*name|contact|attn|attention|person|owner|proprietor|'
                   r'md|director|manager', 40)
    if v and not re.search(r'\d|@', v):
        return v
    m = re.search(r'\b(?:Mr|Mrs|Ms|Dr|Shri|Smt|Thiru)\.?\s+([A-Z][A-Za-z.]+(?:\s[A-Z][A-Za-z.]+){0,2})', text)
    return m.group(1).strip() if m else ''


def _customer_address(lines, segs, company=''):
    addr = _val(segs, r'(?:full\s*|postal\s*|billing\s*|office\s*)?address', 200)
    if addr:
        return addr
    addr = _address(lines)
    if addr:
        return addr
    for i, l in enumerate(lines):
        if re.search(r'(?<!\d)[1-9]\d{5}(?!\d)', l) and not re.search(r'gst|invoice|@', l, re.I):
            parts = [x for x in lines[max(0, i - 2):i + 1]
                     if x != company and not re.search(r'@|www\.|gst|phone|mobile|\+?91|(?<!\d)[6-9]\d{9}', x, re.I)]
            return ', '.join(parts).strip(' ,')
    return ''


def _customer_city(segs, address, text):
    v = _val(segs, r'city|town|location|place', 40)
    if v:
        return v
    for src in (address, text):
        for c in CITIES:
            if re.search(r'\b' + re.escape(c) + r'\b', src or '', re.I):
                return {'Trichy': 'Tiruchirappalli', 'Bangalore': 'Bengaluru',
                        'Pondicherry': 'Puducherry', 'Cochin': 'Kochi',
                        'Trivandrum': 'Thiruvananthapuram', 'Tuticorin': 'Thoothukudi'}.get(c, c)
    m = re.search(r'([A-Za-z][A-Za-z ]{2,25}?)\s*[-\u2013,]?\s*(?<!\d)[1-9]\d{5}(?!\d)', address or '')
    if m and m.group(1).strip().lower() not in STATES:
        return m.group(1).strip().title()
    return ''


def _business_type(segs, name, text):
    v = _val(segs, r'business\s*type|industry|nature\s*of\s*business|type\s*of\s*business', 40)
    if v:
        return v
    head = (name or '') + '\n' + '\n'.join(text.splitlines()[:8])
    for label, pat in BUSINESS:
        if re.search(pat, head, re.I):
            return label
    return ''


def _licence_type(segs, text):
    v = _val(segs, r'licen[cs]e\s*type|plan\s*type|plan', 30) or ''
    probe = (v + ' ' + text).lower()
    if re.search(r'lifetime|perpetual', probe):
        return 'Lifetime'
    if re.search(r'quarterly|3 months', probe):
        return 'Quarterly'
    if re.search(r'monthly|1 month\b', probe):
        return 'Monthly'
    if re.search(r'yearly|annual|1 year|12 months|one year', probe):
        return 'Yearly'
    return ''


def _amounts(segs):
    total = received = 0.0
    amt = r'(?:rs\.?|inr|\u20b9|rupees)?\s*(\d[\d,]*(?:\.\d{1,2})?)'
    for s in segs:
        low = s.lower()
        if re.search(r'received|paid|advance|receipt', low):
            m = re.search(r'(?:received|paid|advance|receipt)[^\d\n]{0,25}' + amt, s, re.I)
            if m:
                try:
                    received = max(received, float(m.group(1).replace(',', '')))
                except ValueError:
                    pass
            continue
        if re.search(r'balance|pending|\bdue\b|outstanding|gst\s*(?:no|number)|users?|systems?|seats?|nodes?', low):
            continue
        m = re.search(r'(?:grand\s*total|net\s*amount|total|amount|price|cost|value|charges?|fees?)'
                      r'[^\d\n]{0,20}' + amt, s, re.I)
        if m:
            try:
                total = max(total, float(m.group(1).replace(',', '')))
            except ValueError:
                pass
    fmt = lambda n: ('%f' % n).rstrip('0').rstrip('.') if n else ''
    return fmt(total), fmt(received)


def parse_customer(text):
    lines = _lines(text)
    segs = _segments(text)
    non_amc = [s for s in segs if not re.search(r'\bamc\b', s, re.I)]
    non_amc_text = '\n'.join(non_amc)

    mobiles = _mobiles(text)
    labelled = re.search(r'(?:mobile|phone|mob|ph|cell|contact\s*(?:no|number))\W{0,10}'
                         r'(?:\+?91[\s\-]?|0)?([6-9]\d{4}[\s\-]?\d{5})', text, re.I)
    phone = re.sub(r'\D', '', labelled.group(1)) if labelled else (mobiles[0] if mobiles else '')
    wa = re.search(r'whats\s*app\W{0,15}(?:\+?91[\s\-]?|0)?([6-9]\d{4}[\s\-]?\d{5})', text, re.I)
    whatsapp = re.sub(r'\D', '', wa.group(1)) if wa else phone

    email = (re.search(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+', text) or [''])[0].lower()
    gst = re.search(r'\b\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]\b', text.upper())
    company = _company(segs, lines)
    address = _customer_address(lines, segs, company)
    total, received = _amounts(segs)

    purchase = (_date_after(text, r'purchase(?:d)?(?:\s*on)?|invoice|bill|order|date\s*of\s*purchase|sold\s*on')
                or _date_after(text, r'date'))
    lic_start = _date_after(non_amc_text, r'licen[cs]e\s*(?:start|from|activation|activated|issued)')
    lic_expiry = _date_after(
        non_amc_text, r'licen[cs]e\s*(?:expiry|expires?|expiring|valid\s*(?:till|until|up\s*to)|ends?)'
                      r'|valid\s*(?:till|until|up\s*to)|expiry|expires?\s*on')
    amc_start = _date_after(text, r'amc\s*(?:start|from|begins?)')
    amc_expiry = _date_after(
        text, r'amc\s*(?:expiry|expires?|valid\s*(?:till|until|up\s*to)|ends?|renewal)')
    demo_date = _date_after(text, r'demo(?:\s*(?:given|done|on))?')

    referral = _val(segs, r'referred\s*by|referral(?:\s*person)?|reference(?:\s*by)?|ref\.?\s*by', 40)
    lead = _val(segs, r'lead\s*source|source', 30)
    if not lead and referral:
        lead = 'Referral'
    if not lead:
        for label, pat in LEAD_SOURCES:
            if re.search(pat, text, re.I):
                lead = label
                break

    users = ''
    m = re.search(r'(\d{1,4})\s*(?:users?|systems?|pcs?|computers?|nodes?|seats?|terminals?|counters?)\b', text, re.I)
    if m:
        users = m.group(1)
    else:
        users = (re.search(r'\d{1,4}', _val(segs, r'(?:covered\s*)?(?:users|systems)', 10)) or [''])[0]

    status = _val(segs, r'(?:client\s*)?status', 20)
    if not status and not total and not purchase and re.search(
            r'\bprospect\b|enquir|inquir|interested\s+in', text, re.I):
        status = 'Lead'

    licence_no = _val(segs, r'licen[cs]e\s*(?:key|number|no\.?|code)', 60)
    return {
        'company_name': company,
        'contact_person': _contact_person(segs, text),
        'phone': phone,
        'whatsapp': whatsapp,
        'email': email,
        'address': address,
        'city': _customer_city(segs, address, text),
        'gst_number': gst.group(0) if gst else '',
        'business_type': _business_type(segs, company, text),
        'status': status,
        'product': _val(segs, r'product|software|item|package|solution|service|purchased', 100),
        'purchase_amount': total,
        'received_amount': received,
        'purchase_date': purchase,
        'licence_type': _licence_type(segs, non_amc_text),
        'licence_number': licence_no,
        'licence_start': lic_start,
        'licence_expiry': lic_expiry,
        'covered_users': users,
        'amc_start': amc_start,
        'amc_expiry': amc_expiry,
        'referral_source': referral,
        'lead_source': lead,
        'demo_given_by': _val(segs, r'demo(?:\s*(?:was))?(?:\s*(?:given|shown|done))?\s*by', 40),
        'demo_date': demo_date,
    }


# ============================================================================
# Clean-up applied to BOTH the free parser and the AI answer
# ============================================================================
DATE_KEYS = {'date_of_birth', 'joining_date', 'end_date', 'purchase_date', 'licence_start',
             'licence_expiry', 'amc_start', 'amc_expiry', 'demo_date'}
MONEY_KEYS = {'purchase_amount', 'received_amount'}
PHONE_KEYS = {'phone', 'whatsapp'}
LICENCE_TYPES = ['Monthly', 'Quarterly', 'Yearly', 'Lifetime', 'Custom']
STATUSES = ['Active', 'Inactive', 'Lead', 'On Hold']

KEYS = {
    'employee': ['name', 'phone', 'email', 'address', 'college', 'passed_out_year', 'qualification',
                 'job_role', 'experience', 'date_of_birth', 'gender', 'joining_date'],
    'intern': ['name', 'phone', 'whatsapp', 'email', 'address', 'college', 'department',
               'passed_out_year', 'qualification', 'domain', 'joining_date', 'duration', 'end_date',
               'mentor', 'project_name'],
    'customer': ['company_name', 'contact_person', 'phone', 'whatsapp', 'email', 'address', 'city',
                 'gst_number', 'business_type', 'status', 'product', 'purchase_amount',
                 'received_amount', 'purchase_date', 'licence_type', 'licence_number',
                 'licence_start', 'licence_expiry', 'covered_users', 'amc_start', 'amc_expiry',
                 'referral_source', 'lead_source', 'demo_given_by', 'demo_date'],
}


def _pick(value, options):
    v = str(value or '').strip().lower()
    for o in options:
        if v == o.lower():
            return o
    return ''


def normalize(kind, data):
    """Only known keys, right types: ISO dates, digit-only phones, plain numbers."""
    out = {}
    for k in KEYS[kind]:
        v = str(data.get(k) or '').strip()
        if k in DATE_KEYS:
            v = to_iso(v)
        elif k in PHONE_KEYS:
            d = re.sub(r'\D', '', v)
            v = d[-10:] if len(d) >= 10 else ''
        elif k in MONEY_KEYS:
            v = _money(v)
        elif k == 'covered_users':
            v = (re.search(r'\d+', v) or [''])[0]
        elif k == 'passed_out_year':
            m = re.search(r'(?<!\d)(19|20)\d{2}(?!\d)', v)
            v = m.group(0) if m and 1950 <= int(m.group(0)) <= date.today().year + 6 else ''
        elif k == 'email':
            v = v.lower() if re.fullmatch(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+', v, re.I) else ''
        elif k == 'licence_type':
            alias = {'annual': 'Yearly', 'year': 'Yearly', '1 year': 'Yearly', 'perpetual': 'Lifetime',
                     'month': 'Monthly', 'quarter': 'Quarterly'}
            v = _pick(alias.get(v.lower(), v), LICENCE_TYPES)
        elif k == 'status':
            v = _pick(v, STATUSES)
        elif k == 'gender':
            v = _pick(v, ['Male', 'Female', 'Other'])
        elif k == 'gst_number':
            v = v.upper() if re.fullmatch(r'\d{2}[A-Za-z]{5}\d{4}[A-Za-z][1-9A-Za-z]Z[0-9A-Za-z]', v) else ''
        out[k] = v
    if kind in ('employee', 'intern'):
        skills = []
        for sk in (data.get('skills') or [])[:12]:
            if isinstance(sk, dict) and str(sk.get('name') or '').strip():
                lvl = sk.get('level') if sk.get('level') in ('Low', 'Medium', 'Excellent') else 'Medium'
                skills.append({'name': str(sk['name']).strip(), 'level': lvl})
        out['skills'] = skills
    return out