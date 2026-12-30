import hashlib
import math
import os
import statistics
import uuid
from collections import Counter, defaultdict
from datetime import date
from pathlib import Path

import joblib
from django.conf import settings
from django.db import DatabaseError, connection, transaction
from django.db.models import Max
from sklearn.cluster import KMeans
from sklearn.feature_extraction import DictVectorizer
from sklearn.linear_model import LinearRegression, LogisticRegression
from sklearn.metrics import (
    f1_score,
    mean_absolute_error,
    precision_score,
    r2_score,
    recall_score,
    silhouette_score,
)
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from api.models import Customer, Employee, Intern
from apps.machine_learning.models import ModelRegistry


USE_CASES = {
    'lead_scoring',
    'sales_trend',
    'customer_segmentation',
    'attendance_analytics',
    'intern_performance',
    'employee_performance',
}
TRAINABLE_USE_CASES = {
    'lead_scoring',
    'sales_trend',
    'customer_segmentation',
    'intern_performance',
}
EMPLOYEE_DISCLAIMER = (
    'Not to be used as the sole basis for hiring, firing, promotion, or any '
    'other high-impact decision.'
)
FEATURE_FIELDS = {
    'lead_scoring': {
        'city', 'business_type', 'product', 'lead_source', 'referral_source',
        'covered_users', 'demo_age_days',
    },
    'customer_segmentation': {
        'city', 'business_type', 'product', 'covered_users',
        'purchase_amount', 'received_amount',
    },
    'intern_performance': {
        'attendance_percentage', 'department', 'domain', 'passed_out_year',
        'skill_level',
    },
}
NUMERIC_FIELDS = {
    'lead_scoring': {'covered_users', 'demo_age_days'},
    'customer_segmentation': {
        'covered_users', 'purchase_amount', 'received_amount',
    },
    'intern_performance': {
        'attendance_percentage', 'passed_out_year',
    },
}


class ModelArtifactError(Exception):
    pass


def _minimum_rows():
    return settings.ML_MIN_TRAINING_ROWS


def _insufficient(use_case, reason, available_rows=0, minimum_rows=None):
    result = {
        'status': 'insufficient_data',
        'use_case': use_case,
        'reason': reason,
        'available_rows': int(available_rows),
        'minimum_rows': int(minimum_rows or _minimum_rows()),
    }
    if use_case in (
        'employee_performance',
        'intern_performance',
        'attendance_analytics',
    ):
        result['disclaimer'] = EMPLOYEE_DISCLAIMER
    return result


def _table_available(model):
    return model._meta.db_table in connection.introspection.table_names()


def _customer_features(row, use_case):
    fields = FEATURE_FIELDS[use_case]
    result = {}
    for field in fields:
        value = row.get(field)
        if value is not None and value != '':
            if field in NUMERIC_FIELDS[use_case]:
                number = float(value)
                if math.isfinite(number):
                    result[field] = number
            else:
                result[field] = str(value).strip()
    if use_case == 'lead_scoring' and row.get('demo_date'):
        result['demo_age_days'] = max(
            0,
            (date.today() - row['demo_date']).days,
        )
    return result


def _training_data(use_case):
    minimum = _minimum_rows()
    if use_case == 'employee_performance':
        rows = 0
        if _table_available(Employee):
            rows = Employee.objects.count()
        return _insufficient(
            use_case,
            'employee_performance_outcomes_not_collected',
            rows,
        )
    if use_case in ('lead_scoring', 'customer_segmentation', 'sales_trend'):
        if not _table_available(Customer):
            return _insufficient(use_case, 'customer_table_unavailable')
    if use_case == 'intern_performance' and not _table_available(Intern):
        return _insufficient(use_case, 'intern_table_unavailable')

    if use_case == 'lead_scoring':
        rows = list(Customer.objects.values(
            'status', 'city', 'business_type', 'product', 'lead_source',
            'referral_source', 'covered_users', 'demo_date',
        ))
        if not rows:
            return _insufficient(use_case, 'no_customer_rows', 0)
        positive = set(settings.ML_LEAD_POSITIVE_STATUSES)
        negative = set(settings.ML_LEAD_NEGATIVE_STATUSES)
        if not positive or not negative:
            return _insufficient(
                use_case,
                'lead_outcome_status_mappings_not_configured',
                len(rows),
            )
        features, labels = [], []
        for row in rows:
            label = (row.get('status') or '').strip().casefold()
            if label in positive:
                target = 1
            elif label in negative:
                target = 0
            else:
                continue
            feature_row = _customer_features(row, use_case)
            if not feature_row:
                continue
            features.append(feature_row)
            labels.append(target)
        count = len(labels)
        if count < minimum:
            return _insufficient(
                use_case,
                'too_few_labeled_customer_outcomes',
                count,
            )
        classes = Counter(labels)
        if len(classes) != 2 or min(classes.values()) < 2:
            return _insufficient(
                use_case,
                'both_outcome_classes_need_multiple_examples',
                count,
            )
        return {
            'features': features,
            'labels': labels,
            'feature_names': sorted(FEATURE_FIELDS[use_case]),
            'training_rows': count,
        }

    if use_case == 'sales_trend':
        rows = Customer.objects.filter(
            purchase_date__isnull=False,
            purchase_amount__isnull=False,
        ).values_list('purchase_date', 'purchase_amount')
        monthly = defaultdict(float)
        for purchased, amount in rows.iterator():
            month_index = purchased.year * 12 + purchased.month
            monthly[month_index] += float(amount)
        periods = sorted(monthly)
        if len(periods) < minimum:
            return _insufficient(
                use_case,
                'too_few_months_with_recorded_purchases',
                len(periods),
                minimum,
            )
        first_period = periods[0]
        features = [
            _sales_features(period - first_period)
            for period in periods
        ]
        return {
            'features': features,
            'labels': [monthly[period] for period in periods],
            'feature_names': ['trend_index', 'month_sin', 'month_cos'],
            'training_rows': len(periods),
            'first_period': first_period,
            'last_period': periods[-1],
            'month_offset': first_period,
        }

    if use_case == 'customer_segmentation':
        rows = Customer.objects.values(
            'city', 'business_type', 'product', 'covered_users',
            'purchase_amount', 'received_amount',
        )
        features = [
            _customer_features(row, use_case)
            for row in rows.iterator()
        ]
        features = [row for row in features if row]
        if len(features) < minimum:
            return _insufficient(
                use_case,
                'too_few_customer_profiles_for_segmentation',
                len(features),
            )
        return {
            'features': features,
            'labels': None,
            'feature_names': sorted(FEATURE_FIELDS[use_case]),
            'training_rows': len(features),
        }

    if use_case == 'intern_performance':
        rows = Intern.objects.values(
            'attendance_percentage', 'department', 'domain',
            'passed_out_year', 'skill_level', 'performance_rating',
        )
        features, labels = [], []
        source_rows = 0
        for row in rows.iterator():
            source_rows += 1
            try:
                target = float(str(row.get('performance_rating') or '').strip())
            except ValueError:
                continue
            if not math.isfinite(target):
                continue
            feature_row = _customer_features(row, use_case)
            if not feature_row:
                continue
            features.append(feature_row)
            labels.append(target)
        count = len(labels)
        if count < minimum:
            reason = (
                'no_intern_rows'
                if source_rows == 0
                else (
                    'numeric_performance_outcomes_required'
                    if count == 0
                    else 'too_few_labeled_intern_outcomes'
                )
            )
            return _insufficient(use_case, reason, count)
        return {
            'features': features,
            'labels': labels,
            'feature_names': sorted(FEATURE_FIELDS[use_case]),
            'training_rows': count,
        }

    return _insufficient(use_case, 'use_case_is_not_trainable')


def _sales_features(month_index):
    month = month_index % 12
    angle = 2 * math.pi * month / 12
    return {
        'trend_index': float(month_index),
        'month_sin': math.sin(angle),
        'month_cos': math.cos(angle),
    }


def attendance_analytics():
    use_case = 'attendance_analytics'
    if not _table_available(Intern):
        return _insufficient(use_case, 'intern_table_unavailable')
    values = [
        float(value)
        for value in Intern.objects.filter(
            attendance_percentage__isnull=False,
        ).values_list('attendance_percentage', flat=True)
        if math.isfinite(float(value))
    ]
    if len(values) < _minimum_rows():
        return _insufficient(
            use_case,
            'too_few_recorded_attendance_values',
            len(values),
        )
    return {
        'status': 'ok',
        'use_case': use_case,
        'source_rows': len(values),
        'mean_percentage': round(statistics.mean(values), 2),
        'median_percentage': round(statistics.median(values), 2),
        'below_80_percent': sum(value < 80 for value in values),
        'disclaimer': EMPLOYEE_DISCLAIMER,
    }


def _pipeline(estimator):
    return Pipeline([
        ('features', DictVectorizer(sparse=True, sort=True)),
        ('scale', StandardScaler(with_mean=False)),
        ('model', estimator),
    ])


def _split_indices(count, test_size=0.25, labels=None):
    indexes = list(range(count))
    return train_test_split(
        indexes,
        test_size=test_size,
        random_state=42,
        stratify=labels,
    )


def _model_root():
    root = Path(settings.AI_MODEL_STORAGE_ROOT).expanduser()
    if not root.is_absolute():
        root = Path(settings.BASE_DIR) / root
    return root.resolve()


def _sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as artifact:
        for chunk in iter(lambda: artifact.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def _register_model(use_case, algorithm, model_object, metadata, data, metrics, created_by):
    ModelRegistry.objects.filter(
        use_case=use_case,
        is_active=True,
    ).update(is_active=False)
    latest = ModelRegistry.objects.filter(use_case=use_case).aggregate(
        latest=Max('version'),
    )['latest'] or 0
    version = latest + 1
    root = _model_root()
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    artifact_name = f'{use_case}-v{version}-{uuid.uuid4().hex}.joblib'
    artifact_path = root / artifact_name
    temporary_path = root / f'.{artifact_name}.tmp'
    joblib.dump({
        'model': model_object,
        'metadata': metadata,
        'use_case': use_case,
    }, temporary_path)
    os.replace(temporary_path, artifact_path)
    checksum = _sha256(artifact_path)
    try:
        with transaction.atomic():
            ModelRegistry.objects.filter(
                use_case=use_case,
                is_active=True,
            ).update(is_active=False)
            registry = ModelRegistry.objects.create(
                use_case=use_case,
                version=version,
                algorithm=algorithm,
                artifact_name=artifact_name,
                artifact_sha256=checksum,
                training_rows=data['training_rows'],
                feature_names=data['feature_names'],
                metrics=metrics,
                is_active=True,
                created_by=created_by,
            )
    except DatabaseError:
        artifact_path.unlink(missing_ok=True)
        raise
    return registry


def train_model(use_case, created_by=None):
    if use_case not in USE_CASES:
        raise ValueError('Unknown ML use case.')
    if use_case == 'attendance_analytics':
        return attendance_analytics()
    if use_case not in TRAINABLE_USE_CASES:
        return _training_data(use_case)

    data = _training_data(use_case)
    if data.get('status') == 'insufficient_data':
        return data

    features = data['features']
    labels = data.get('labels')
    if use_case == 'sales_trend':
        test_count = max(3, math.ceil(len(features) * 0.2))
        split_at = len(features) - test_count
        if split_at < 2:
            return _insufficient(
                use_case,
                'too_few_training_periods_after_holdout',
                len(features),
            )
        train_indexes = list(range(split_at))
        test_indexes = list(range(split_at, len(features)))
        model = _pipeline(LinearRegression())
        model.fit(
            [features[index] for index in train_indexes],
            [labels[index] for index in train_indexes],
        )
        predicted = model.predict([features[index] for index in test_indexes])
        actual = [labels[index] for index in test_indexes]
        metrics = {
            'mae': float(mean_absolute_error(actual, predicted)),
            'r2': float(r2_score(actual, predicted)),
            'holdout_periods': len(test_indexes),
        }
        final_model = _pipeline(LinearRegression())
        final_model.fit(features, labels)
        metadata = {
            'last_period': data['last_period'],
            'month_offset': data['month_offset'],
        }
        algorithm = 'LinearRegression'
    elif use_case == 'lead_scoring':
        try:
            train_indexes, test_indexes = _split_indices(
                len(features),
                labels=labels,
            )
        except ValueError:
            return _insufficient(
                use_case,
                'stratified_train_test_split_not_possible',
                len(features),
            )
        model = _pipeline(LogisticRegression(
            class_weight='balanced',
            max_iter=1000,
        ))
        model.fit(
            [features[index] for index in train_indexes],
            [labels[index] for index in train_indexes],
        )
        actual = [labels[index] for index in test_indexes]
        predicted = model.predict([features[index] for index in test_indexes])
        metrics = {
            'precision': float(precision_score(actual, predicted, zero_division=0)),
            'recall': float(recall_score(actual, predicted, zero_division=0)),
            'f1': float(f1_score(actual, predicted, zero_division=0)),
            'holdout_rows': len(test_indexes),
        }
        final_model = _pipeline(LogisticRegression(
            class_weight='balanced',
            max_iter=1000,
        ))
        final_model.fit(features, labels)
        metadata = {
            'positive_statuses': list(settings.ML_LEAD_POSITIVE_STATUSES),
            'negative_statuses': list(settings.ML_LEAD_NEGATIVE_STATUSES),
        }
        algorithm = 'LogisticRegression'
    elif use_case == 'customer_segmentation':
        train_indexes, test_indexes = _split_indices(len(features))
        model = _pipeline(KMeans(
            n_clusters=3,
            n_init=10,
            random_state=42,
        ))
        train_features = [features[index] for index in train_indexes]
        test_features = [features[index] for index in test_indexes]
        model.fit(train_features)
        train_labels = model.predict(train_features)
        test_labels = model.predict(test_features)
        if len(set(train_labels)) < 2:
            return _insufficient(
                use_case,
                'customer_profiles_do_not_form_distinct_segments',
                len(features),
            )
        if 1 < len(set(test_labels)) < len(test_labels):
            holdout_silhouette = silhouette_score(
                model[:-1].transform(test_features),
                test_labels,
            )
        else:
            return _insufficient(
                use_case,
                'held_out_profiles_do_not_support_silhouette_metric',
                len(features),
            )
        metrics = {
            'silhouette_score': float(holdout_silhouette),
            'holdout_rows': len(test_indexes),
            'clusters': 3,
        }
        final_model = _pipeline(KMeans(
            n_clusters=3,
            n_init=10,
            random_state=42,
        ))
        final_model.fit(features)
        metadata = {'clusters': 3}
        algorithm = 'KMeans'
    else:
        try:
            train_indexes, test_indexes = _split_indices(len(features))
        except ValueError:
            return _insufficient(
                use_case,
                'train_test_split_not_possible',
                len(features),
            )
        model = _pipeline(LinearRegression())
        model.fit(
            [features[index] for index in train_indexes],
            [labels[index] for index in train_indexes],
        )
        actual = [labels[index] for index in test_indexes]
        predicted = model.predict([features[index] for index in test_indexes])
        metrics = {
            'mae': float(mean_absolute_error(actual, predicted)),
            'r2': float(r2_score(actual, predicted)),
            'holdout_rows': len(test_indexes),
        }
        final_model = _pipeline(LinearRegression())
        final_model.fit(features, labels)
        metadata = {}
        algorithm = 'LinearRegression'

    registry = _register_model(
        use_case,
        algorithm,
        final_model,
        metadata,
        data,
        metrics,
        created_by,
    )
    result = {
        'status': 'trained',
        'use_case': use_case,
        'version': registry.version,
        'training_rows': registry.training_rows,
        'metrics': registry.metrics,
    }
    if use_case == 'intern_performance':
        result['disclaimer'] = EMPLOYEE_DISCLAIMER
    return result


def train_all_models(created_by=None):
    return {
        use_case: train_model(use_case, created_by=created_by)
        for use_case in sorted(USE_CASES)
    }


def _validated_features(use_case, features):
    if not isinstance(features, dict) or not features:
        raise ValueError('Provide a non-empty features object.')
    allowed = FEATURE_FIELDS[use_case]
    unknown = set(features) - allowed
    if unknown:
        raise ValueError(
            'Unsupported feature field(s): ' + ', '.join(sorted(unknown))
        )
    cleaned = {}
    for key, value in features.items():
        if value is None:
            continue
        if isinstance(value, (dict, list)):
            raise ValueError(f'Feature {key} must be a scalar value.')
        if key in NUMERIC_FIELDS[use_case]:
            try:
                numeric = float(value)
            except (TypeError, ValueError) as exc:
                raise ValueError(f'Feature {key} must be numeric.') from exc
            if not math.isfinite(numeric):
                raise ValueError(f'Feature {key} must be finite.')
            cleaned[key] = numeric
        else:
            cleaned[key] = str(value).strip()
    if not cleaned:
        raise ValueError('Provide at least one non-empty feature.')
    return cleaned


def _load_registered_artifact(registry):
    root = _model_root()
    artifact_name = Path(registry.artifact_name).name
    if artifact_name != registry.artifact_name:
        raise ModelArtifactError('Invalid model artifact path.')
    path = (root / artifact_name).resolve()
    if path.parent != root or not path.is_file():
        raise ModelArtifactError('Model artifact is missing.')
    if _sha256(path) != registry.artifact_sha256:
        raise ModelArtifactError('Model artifact checksum mismatch.')
    try:
        return joblib.load(path)
    except (OSError, EOFError, ImportError, ValueError, KeyError) as exc:
        raise ModelArtifactError('Model artifact could not be loaded.') from exc


def predict_use_case(use_case, features=None):
    if use_case not in USE_CASES:
        raise ValueError('Unknown ML use case.')
    if features is not None and use_case not in FEATURE_FIELDS:
        raise ValueError('This use case does not accept feature input.')
    if use_case == 'attendance_analytics':
        return attendance_analytics()
    if use_case == 'employee_performance':
        return _training_data(use_case)
    if use_case == 'intern_performance' and features is not None:
        features = _validated_features(use_case, features)
    elif use_case in ('lead_scoring', 'customer_segmentation') and features is not None:
        features = _validated_features(use_case, features)

    registry = ModelRegistry.objects.filter(
        use_case=use_case,
        is_active=True,
    ).order_by('-version').first()
    if registry is None:
        readiness = _training_data(use_case)
        if readiness.get('status') == 'insufficient_data':
            return readiness
        return _insufficient(
            use_case,
            'model_not_trained',
            readiness.get('training_rows', 0),
        )
    artifact = _load_registered_artifact(registry)
    model = artifact['model']

    if use_case == 'sales_trend':
        last_period = int(artifact['metadata']['last_period'])
        month_offset = int(artifact['metadata']['month_offset'])
        next_month = last_period + 1
        prediction = float(model.predict([_sales_features(next_month - month_offset)])[0])
        month = (next_month - 1) % 12 + 1
        return {
            'status': 'predicted',
            'use_case': use_case,
            'forecast_month': f'{(next_month - month) // 12}-{month:02d}',
            'predicted_sales': max(0.0, prediction),
            'model_version': registry.version,
            'metrics': registry.metrics,
        }

    if features is None:
        raise ValueError('Provide model input in the features object.')
    if use_case == 'lead_scoring':
        probability = float(model.predict_proba([features])[0][1])
        return {
            'status': 'predicted',
            'use_case': use_case,
            'lead_score': round(probability, 4),
            'model_version': registry.version,
            'metrics': registry.metrics,
        }
    if use_case == 'customer_segmentation':
        segment = int(model.predict([features])[0])
        return {
            'status': 'predicted',
            'use_case': use_case,
            'segment': segment,
            'model_version': registry.version,
            'metrics': registry.metrics,
        }
    prediction = float(model.predict([features])[0])
    return {
        'status': 'predicted',
        'use_case': use_case,
        'performance_estimate': prediction,
        'model_version': registry.version,
        'metrics': registry.metrics,
        'disclaimer': EMPLOYEE_DISCLAIMER,
    }
