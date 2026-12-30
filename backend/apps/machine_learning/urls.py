from django.urls import path

from . import views

urlpatterns = [
    path('models/', views.model_registry),
    path('predict/<str:use_case>/', views.predict),
]
