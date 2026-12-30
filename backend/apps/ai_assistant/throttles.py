from rest_framework.throttling import UserRateThrottle


class AIAssistantUserThrottle(UserRateThrottle):
    scope = 'ai_assistant'
