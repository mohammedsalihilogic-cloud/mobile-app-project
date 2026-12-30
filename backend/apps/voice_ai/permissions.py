from rest_framework.permissions import BasePermission


class IsVoiceAIStaffMember(BasePermission):
    message = 'Voice AI access is restricted to staff managers.'

    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (user.is_staff or user.is_superuser)
        )
