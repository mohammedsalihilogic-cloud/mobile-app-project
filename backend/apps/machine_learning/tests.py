import tempfile
from pathlib import Path
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from rest_framework.test import APIClient

from services.prediction_service import _sales_features, train_model
from .models import ModelRegistry


class MachineLearningEndpointTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.admin = get_user_model().objects.create_user(
            username='ml-admin',
            password='test-password',
            is_staff=True,
        )
        self.user = get_user_model().objects.create_user(
            username='ml-user',
            password='test-password',
        )

    def test_prediction_endpoint_requires_admin_role(self):
        self.client.force_authenticate(self.user)
        response = self.client.post(
            '/api/ml/predict/lead_scoring/',
            {'features': {'city': 'Chennai'}},
            format='json',
        )
        self.assertEqual(response.status_code, 403)

    def test_prediction_endpoint_requires_authentication(self):
        response = self.client.post(
            '/api/ml/predict/lead_scoring/',
            format='json',
        )
        self.assertEqual(response.status_code, 401)

    def test_empty_business_data_returns_insufficient_data(self):
        self.client.force_authenticate(self.admin)
        response = self.client.post(
            '/api/ml/predict/customer_segmentation/',
            format='json',
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['status'], 'insufficient_data')
        self.assertGreaterEqual(len(response.data['reason']), 1)
        self.assertEqual(response.data['available_rows'], 0)
        self.assertGreater(response.data['minimum_rows'], 0)

    def test_employee_insight_always_includes_high_impact_disclaimer(self):
        self.client.force_authenticate(self.admin)
        response = self.client.post(
            '/api/ml/predict/employee_performance/',
            format='json',
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['status'], 'insufficient_data')
        self.assertIn('sole basis', response.data['disclaimer'])

    def test_attendance_insight_includes_disclaimer_even_when_insufficient(self):
        self.client.force_authenticate(self.admin)
        response = self.client.post(
            '/api/ml/predict/attendance_analytics/',
            format='json',
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['status'], 'insufficient_data')
        self.assertIn('sole basis', response.data['disclaimer'])

    def test_registry_metrics_are_visible_only_to_admin(self):
        ModelRegistry.objects.create(
            use_case='sales_trend',
            version=1,
            algorithm='LinearRegression',
            artifact_name='sales-trend-v1.joblib',
            artifact_sha256='0' * 64,
            training_rows=30,
            feature_names=['trend_index'],
            metrics={'mae': 12.5, 'r2': 0.8},
        )
        self.client.force_authenticate(self.admin)
        response = self.client.get('/api/ml/models/')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data[0]['metrics']['mae'], 12.5)

        self.client.force_authenticate(self.user)
        response = self.client.get('/api/ml/models/')
        self.assertEqual(response.status_code, 403)

    def test_training_with_unavailable_source_does_not_create_model(self):
        result = train_model('lead_scoring')
        self.assertEqual(result['status'], 'insufficient_data')
        self.assertEqual(ModelRegistry.objects.count(), 0)

    def test_training_persists_holdout_metrics_and_versioned_artifact(self):
        examples = [
            {'city': 'Chennai' if index % 2 else 'Madurai'}
            for index in range(40)
        ]
        labels = [index % 2 for index in range(40)]
        training_data = {
            'features': examples,
            'labels': labels,
            'feature_names': ['city'],
            'training_rows': 40,
        }
        with tempfile.TemporaryDirectory() as storage:
            with (
                override_settings(AI_MODEL_STORAGE_ROOT=storage),
                patch(
                    'services.prediction_service._training_data',
                    return_value=training_data,
                ),
            ):
                result = train_model('lead_scoring')

            registry = ModelRegistry.objects.get(use_case='lead_scoring')
            self.assertEqual(result['status'], 'trained')
            self.assertEqual(registry.version, 1)
            self.assertEqual(registry.training_rows, 40)
            self.assertEqual(
                set(registry.metrics),
                {'precision', 'recall', 'f1', 'holdout_rows'},
            )
            self.assertEqual(registry.metrics['holdout_rows'], 10)
            self.assertTrue((Path(storage) / registry.artifact_name).is_file())

    def test_regression_and_clustering_train_with_held_out_metrics(self):
        first_period = 2020 * 12 + 1
        sales_features = [_sales_features(index) for index in range(36)]
        datasets = {
            'sales_trend': {
                'features': sales_features,
                'labels': [100.0 + index * 3 for index in range(36)],
                'feature_names': ['trend_index', 'month_sin', 'month_cos'],
                'training_rows': 36,
                'first_period': first_period,
                'last_period': first_period + 35,
                'month_offset': first_period,
            },
            'customer_segmentation': {
                'features': [
                    {
                        'business_type': f'type-{index % 3}',
                        'purchase_amount': float((index % 3) * 1000),
                    }
                    for index in range(60)
                ],
                'labels': None,
                'feature_names': ['business_type', 'purchase_amount'],
                'training_rows': 60,
            },
            'intern_performance': {
                'features': [
                    {'attendance_percentage': float(40 + index)}
                    for index in range(40)
                ],
                'labels': [1.0 + index * 0.05 for index in range(40)],
                'feature_names': ['attendance_percentage'],
                'training_rows': 40,
            },
        }
        expected_metrics = {
            'sales_trend': {'mae', 'r2', 'holdout_periods'},
            'customer_segmentation': {
                'silhouette_score', 'holdout_rows', 'clusters',
            },
            'intern_performance': {'mae', 'r2', 'holdout_rows'},
        }
        with tempfile.TemporaryDirectory() as storage:
            with (
                override_settings(AI_MODEL_STORAGE_ROOT=storage),
                patch(
                    'services.prediction_service._training_data',
                    side_effect=lambda use_case: datasets[use_case],
                ),
            ):
                for use_case, metric_names in expected_metrics.items():
                    with self.subTest(use_case=use_case):
                        result = train_model(use_case)
                        self.assertEqual(result['status'], 'trained')
                        registry = ModelRegistry.objects.get(use_case=use_case)
                        self.assertEqual(set(registry.metrics), metric_names)
                        self.assertTrue(
                            (Path(storage) / registry.artifact_name).is_file()
                        )

    def test_unknown_feature_is_rejected(self):
        self.client.force_authenticate(self.admin)
        response = self.client.post(
            '/api/ml/predict/lead_scoring/',
            {'features': {'email': 'private@example.test'}},
            format='json',
        )
        self.assertEqual(response.status_code, 400)
        self.assertIn('Unsupported feature', response.data['detail'])
