from rest_framework.throttling import UserRateThrottle


class DocumentAIUserThrottle(UserRateThrottle):
    scope = 'ai_assistant'
