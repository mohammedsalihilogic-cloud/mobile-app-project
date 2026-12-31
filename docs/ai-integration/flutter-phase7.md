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

- Document scanning is queued and polled so OCR and extraction do not hold the
  upload request open. If the task broker is unavailable, Django uses a
  single-thread local worker. PaddleOCR is initialized once per backend worker.
- Android/iOS image capture and gallery selection open a crop-and-rotate step.
  Low-quality images prompt the user to retake or choose another file.
- OCR lines and extracted fields below the configured confidence threshold are
  highlighted for checking. Email, phone, and ISO date fields are validated;
  invalid values are not silently changed, and missing values stay empty.
- Low-resolution OCR inputs are upscaled and sharpened; suspicious email
  suffixes are shown as review warnings without changing the extracted value.
- An editable review is opened after extraction. Customer/employee/intern data
  is only written after the user confirms `/api/document-ai/confirm/`.
- Scanner uploads accept JPG, JPEG, PNG, or PDF up to 8 MB.
- Voice customer extraction is reviewed before `/api/voice/confirm/`.
- Voice Assistant defaults to English and provides an explicit Tamil / Tanglish
  speech option. Tamil-mode replies are requested in Latin-script Tanglish.
  Tamil/Tanglish navigation uses the local intent matcher and keeps the same
  role checks and supported destinations.
- Voice recording stops 1.5 seconds after speech ends (with a 60-second cap)
  and immediately routes clear navigation, list, and search commands.
- Voice add commands accept explicit `name` and `phone` labels, open the
  existing editable form, and leave all other fields untouched. Voice-created
  records are saved only after the form's Save tap or an explicit spoken/tapped
  yes confirmation; voice delete commands are not supported.
- Generated report/draft content is reviewed before `/api/ai/drafts`.
- Employee and lead models are read-only predictions; no database write is performed.

On Windows, if `E:\paddlex-cache` exists it is used as the default PaddleX
cache; otherwise the backend uses `.paddlex`. `PADDLE_OCR_MODEL_CACHE` can
override this path. Do not fetch a model unless explicitly approved.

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
5. Scan or select a document, verify crop/rotate, confidence highlighting and
   any retake prompt, edit extracted fields, cancel once, then confirm save.
6. Tap the Voice Assistant mic once, say a navigation/list/search command, and
   pause to verify it runs after silence without Analyze. Try
   `add employee name Ana Smith phone 9876543210` and the customer equivalent;
   verify only labeled fields are prefilled and the existing form remains
   editable. Try spoken yes/no confirmation and the Save tap, and verify delete
   remains tap-only. Also check Tamil/Tanglish commands and role restrictions.
7. Confirm voice data and verify one customer is created.
8. Generate a report draft, edit it, and confirm before saving.
9. Login as a non-admin and verify Automation History and Employee Insights are hidden.
10. Login as a superuser and verify both admin screens load task/workflow logs.

Per-field real-sample accuracy (clear/blurry/rotated photos, visiting cards,
resumes, and PDFs) is NOT TESTED until labeled samples and expected values are
provided in `E:\ocr-samples`. Do not infer sample accuracy from synthetic tests.
