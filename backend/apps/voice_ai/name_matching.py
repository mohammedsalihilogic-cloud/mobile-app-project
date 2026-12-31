import re
import unicodedata
from difflib import SequenceMatcher

from api.models import Customer, Employee, Intern


_NAME_FIELDS = (
    ('employee', Employee, 'employee_name'),
    ('intern', Intern, 'intern_name'),
    ('customer', Customer, 'company_name'),
)
_ENTITY_MARKERS = {
    'employee': 'employee',
    'employees': 'employee',
    'staff': 'employee',
    'intern': 'intern',
    'interns': 'intern',
    'customer': 'customer',
    'customers': 'customer',
    'client': 'customer',
    'clients': 'customer',
}
_NAME_BOUNDARIES = {
    'after', 'and', 'at', 'before', 'check', 'create', 'for', 'from', 'in',
    'intern', 'employee', 'customer', 'mark', 'on', 'or', 'please', 'show',
    'then', 'today', 'tomorrow', 'with',
}
_NAME_FILLERS = {'a', 'an', 'called', 'named', 'the'}
_TOKEN_PATTERN = re.compile(r"[^\W_]+(?:['’][^\W_]+)*", re.UNICODE)
_MIN_MATCH_SCORE = 0.34
_MAX_NAME_OPTIONS = 5
_MAX_HOTWORD_NAMES = 24
_MAX_HOTWORD_CHARACTERS = 256
_SOUNDEX_GROUPS = {
    **dict.fromkeys('bfpv', '1'),
    **dict.fromkeys('cgjkqsxz', '2'),
    **dict.fromkeys('dt', '3'),
    **dict.fromkeys('l', '4'),
    **dict.fromkeys('mn', '5'),
    **dict.fromkeys('r', '6'),
}


def _normalize(value):
    normalized = unicodedata.normalize('NFKC', value or '').casefold()
    return ' '.join(_TOKEN_PATTERN.findall(normalized))


def _soundex(word):
    if not word:
        return ''
    first = word[0].upper()
    previous = _SOUNDEX_GROUPS.get(word[0], '0')
    digits = []
    for character in word[1:]:
        code = _SOUNDEX_GROUPS.get(character, '0')
        if code != '0' and code != previous:
            digits.append(code)
        previous = code
    return (first + ''.join(digits) + '000')[:4]


def get_visible_voice_names(user):
    if not (
        getattr(user, 'is_authenticated', False)
        and (getattr(user, 'is_staff', False) or getattr(user, 'is_superuser', False))
    ):
        return []

    records = []
    for entity_type, model, name_field in _NAME_FIELDS:
        rows = model.objects.order_by('-id').values_list('id', name_field)
        records.extend(
            {
                'id': record_id,
                'entity_type': entity_type,
                'name': name.strip(),
            }
            for record_id, name in rows
            if isinstance(name, str) and name.strip()
        )
    return records


def build_voice_hotwords(records):
    records_by_type = {
        entity_type: [
            record['name']
            for record in records
            if record['entity_type'] == entity_type
        ]
        for entity_type, _model, _field in _NAME_FIELDS
    }
    selected = []
    seen = set()
    while len(selected) < _MAX_HOTWORD_NAMES:
        consumed = False
        for entity_type, _model, _field in _NAME_FIELDS:
            names = records_by_type[entity_type]
            if names:
                name = names.pop(0)
                consumed = True
                normalized = _normalize(name)
                candidate = ', '.join((*selected, name))
                if (
                    normalized
                    and normalized not in seen
                    and len(candidate) <= _MAX_HOTWORD_CHARACTERS
                ):
                    selected.append(name)
                    seen.add(normalized)
                    if len(selected) >= _MAX_HOTWORD_NAMES:
                        break
        if not consumed:
            break
    return ', '.join(selected)


def find_uncertain_voice_name_matches(text, records):
    tokens = list(_TOKEN_PATTERN.finditer(text or ''))
    record_names = {
        entity_type: []
        for entity_type, _model, _field in _NAME_FIELDS
    }
    for record in records:
        entity_type = record['entity_type']
        normalized = _normalize(record['name'])
        if normalized:
            record_names.setdefault(entity_type, []).append(
                (record, normalized, normalized.split())
            )

    matches = []
    for marker_index, token in enumerate(tokens):
        entity_type = _ENTITY_MARKERS.get(_normalize(token.group()))
        if entity_type is None:
            continue

        name_start = marker_index + 1
        while (
            name_start < len(tokens)
            and _normalize(tokens[name_start].group()) in _NAME_FILLERS
        ):
            name_start += 1
        if name_start >= len(tokens):
            continue

        best_window = None
        for end_index in range(name_start, min(name_start + 4, len(tokens))):
            word = _normalize(tokens[end_index].group())
            if word in _NAME_BOUNDARIES:
                break
            phrase = text[tokens[name_start].start():tokens[end_index].end()]
            normalized_phrase = _normalize(phrase)
            if not normalized_phrase:
                continue
            scored = []
            phrase_words = normalized_phrase.split()
            for record, normalized_name, name_words in record_names.get(entity_type, []):
                score = (
                    1.0
                    if normalized_phrase == normalized_name
                    else SequenceMatcher(
                        None,
                        normalized_phrase,
                        normalized_name,
                    ).ratio()
                )
                if normalized_phrase in name_words:
                    score = max(score, 0.86)
                if phrase_words:
                    score = max(
                        score,
                        max(
                            SequenceMatcher(None, word, name_word).ratio()
                            for word in phrase_words
                            for name_word in name_words
                        ) * 0.86,
                    )
                    score = max(
                        score,
                        max(
                            SequenceMatcher(
                                None,
                                _soundex(phrase_word),
                                _soundex(name_word),
                            ).ratio()
                            for phrase_word in phrase_words
                            for name_word in name_words
                        ) * 0.9,
                    )
                if score >= _MIN_MATCH_SCORE:
                    scored.append((score, record))
            if not scored:
                continue
            scored.sort(
                key=lambda item: (
                    -item[0],
                    item[1]['name'].casefold(),
                    str(item[1]['id']),
                )
            )
            if (
                best_window is None
                or scored[0][0] > best_window[0][0][0]
                or (
                    scored[0][0] == best_window[0][0][0]
                    and len(normalized_phrase) > len(_normalize(best_window[1]))
                )
            ):
                best_window = (
                    scored,
                    phrase,
                    tokens[name_start].start(),
                    tokens[end_index].end(),
                )

        if best_window is None:
            continue

        scored, phrase, start, end = best_window
        exact_matches = [
            record
            for score, record in scored
            if score == 1 and _normalize(record['name']) == _normalize(phrase)
        ]
        competing_matches = [
            (score, record)
            for score, record in scored
            if score >= max(0.78, scored[0][0] - 0.2)
        ]
        if len(exact_matches) == 1 and len(competing_matches) == 1:
            continue

        if len(exact_matches) > 1:
            closest = exact_matches
        else:
            closest = [
                record
                for score, record in scored
                if score >= max(_MIN_MATCH_SCORE, scored[0][0] - 0.22)
            ][:_MAX_NAME_OPTIONS]
        if not closest:
            continue
        matches.append({
            'recognized_text': phrase,
            'start': len(text[:start].encode('utf-16-le')) // 2,
            'end': len(text[:end].encode('utf-16-le')) // 2,
            'entity_type': entity_type,
            'options': [
                {
                    'id': record['id'],
                    'entity_type': record['entity_type'],
                    'name': record['name'],
                }
                for record in closest
            ],
        })
    return matches
