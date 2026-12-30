from django.urls import path

from . import views

urlpatterns = [
    path('chat/', views.chat),
    path('resume-analyze/', views.resume_analyze),
    path('extract/', views.extract),
    path('summarize/', views.summarize),
    path('query/', views.natural_language_query),
]
