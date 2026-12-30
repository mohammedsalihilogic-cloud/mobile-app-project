from django.contrib import admin
from django.http import JsonResponse
from django.urls import path, include


def service_index(request):
    return JsonResponse({
        'service': 'iLOGIC Tech API',
        'status': 'ok',
        'endpoints': {
            'login': '/api/login/',
            'admin': '/admin/',
        },
        'flutter_web': 'Run the Flutter app separately with flutter run -d chrome.',
    })


urlpatterns = [
    path('', service_index),
    path('admin/', admin.site.urls),
    path('api/', include('api.urls')),
]