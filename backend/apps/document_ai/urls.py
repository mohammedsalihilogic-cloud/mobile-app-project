from django.urls import path

from . import views


urlpatterns = [
    path('scan/', views.scan, name='document-ai-scan'),
    path('scan/<int:scan_id>/', views.scan_status, name='document-ai-scan-status'),
    path('confirm/', views.confirm, name='document-ai-confirm'),
]
