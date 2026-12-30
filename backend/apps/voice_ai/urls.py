from django.urls import path

from . import views


urlpatterns = [
    path('transcribe/', views.transcribe, name='voice-transcribe'),
    path('command/', views.command, name='voice-command'),
    path('confirm/', views.confirm, name='voice-confirm'),
]
