from rest_framework.permissions import BasePermission


def user_role(user):
    if not user or not user.is_authenticated:
        return 'Anonymous'
    if user.is_superuser:
        return 'Admin'
    if user.is_staff:
        return 'Staff'
    return 'User'


class IsStaffOrAdmin(BasePermission):
    message = 'Access is restricted to iLOGIC staff and admins.'

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user and user.is_authenticated and (user.is_staff or user.is_superuser)
        )


class IsAdminOnly(BasePermission):
    message = 'This action is restricted to administrators.'

    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and user.is_superuser)
