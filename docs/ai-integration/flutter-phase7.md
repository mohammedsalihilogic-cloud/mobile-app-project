# Phase 7 Flutter UI

## Screens

- AI Assistant
- AI Resume Analyzer
- Document Scanner
- AI Reports Dashboard
- Employee Insights
- Customer Lead Scoring
- Voice Assistant
- Automation History

The AI workspace is reached through the existing **AI Center** bottom-navigation item.
Existing AI Center behavior remains unchanged; the bottom-navigation item now opens
the Phase 7 hub.

## Confirmation behavior

- Document extraction is reviewed before `/api/document-ai/confirm/`.
- Voice customer extraction is reviewed before `/api/voice/confirm/`.
- Generated report/draft content is reviewed before `/api/ai/drafts`.
- Employee and lead models are read-only predictions; no database write is performed.

## Role visibility

The login API now returns `is_staff`, `is_superuser`, and `is_admin`.
Automation History and Employee Insights require `is_superuser` in the Flutter UI.
Backend endpoints independently enforce admin/staff permissions.

No Grok API key, n8n credentials, HMAC secrets, or Django credentials are embedded
in the app. Only Django API routes are called; the backend calls Grok.

## Android/iOS permissions

Android:

- `CAMERA`
- `RECORD_AUDIO`
- `INTERNET`

iOS:

- `NSCameraUsageDescription`
- `NSMicrophoneUsageDescription`
- `NSSpeechRecognitionUsageDescription`

## Run commands

```powershell
flutter pub get
flutter analyze
flutter test test/ai_phase7_widget_test.dart
```

## Manual test steps

1. Start Django and login with a staff account.
2. Open AI Center and verify all staff-visible cards.
3. Send English and Tamil messages in AI Assistant.
4. Paste resume text and verify the analysis state.
5. Scan or select a document, edit extracted fields, cancel once, then confirm save.
6. Verify a voice transcript can be edited and that customer data is not saved before confirmation.
7. Confirm voice data and verify one customer is created.
8. Generate a report draft, edit it, and confirm before saving.
9. Login as a non-admin and verify Automation History and Employee Insights are hidden.
10. Login as a superuser and verify both admin screens load task/workflow logs.
