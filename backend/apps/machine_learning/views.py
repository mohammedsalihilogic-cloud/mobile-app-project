from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAdminUser, IsAuthenticated
from rest_framework.response import Response

from .models import ModelRegistry
from services.prediction_service import (
    EMPLOYEE_DISCLAIMER,
    ModelArtifactError,
    USE_CASES,
    predict_use_case,
)


@api_view(['GET'])
@permission_classes([IsAuthenticated, IsAdminUser])
def model_registry(request):
    rows = ModelRegistry.objects.order_by('use_case', '-version')
    results = []
    for row in rows:
        result = {
            'use_case': row.use_case,
            'version': row.version,
            'algorithm': row.algorithm,
            'training_rows': row.training_rows,
            'feature_names': row.feature_names,
            'metrics': row.metrics,
            'is_active': row.is_active,
            'created_at': row.created_at.isoformat(),
        }
        if row.use_case == 'intern_performance':
            result['disclaimer'] = EMPLOYEE_DISCLAIMER
        results.append(result)
    return Response(results)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsAdminUser])
def predict(request, use_case):
    if use_case not in USE_CASES:
        return Response(
            {'detail': 'Unknown ML use case.'},
            status=status.HTTP_404_NOT_FOUND,
        )
    features = request.data.get('features')
    if features is not None and not isinstance(features, dict):
        return Response(
            {'detail': 'features must be a JSON object.'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    try:
        result = predict_use_case(use_case, features=features)
    except ValueError as exc:
        return Response(
            {'detail': str(exc)},
            status=status.HTTP_400_BAD_REQUEST,
        )
    except ModelArtifactError:
        result = {
            'status': 'model_unavailable',
            'reason': 'The registered model artifact is missing or invalid.',
        }
        if use_case in (
            'employee_performance',
            'intern_performance',
            'attendance_analytics',
        ):
            result['disclaimer'] = EMPLOYEE_DISCLAIMER
        return Response(result, status=status.HTTP_503_SERVICE_UNAVAILABLE)
    return Response(result)
