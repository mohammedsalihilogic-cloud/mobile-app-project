from rest_framework.throttling import UserRateThrottle


class VoiceAIUserThrottle(UserRateThrottle):
    scope = 'ai_assistant'
