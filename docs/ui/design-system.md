# iLOGIC Glass UI Design System

The reusable UI layer lives in `lib/core/ui/`. Existing CRUD and navigation code is unchanged; use this layer for new AI screens and newly added components.

## Import

```dart
import 'package:ilogic_mobile_app/core/ui/index.dart';
```

## Theme

The app uses `AppTheme.light` and `AppTheme.dark`. The root `IlogicApp` exposes a light/dark toggle on the login page.

```dart
MaterialApp(
  theme: AppTheme.light,
  darkTheme: AppTheme.dark,
  themeMode: ThemeMode.system,
);
```

Use semantic tokens through `context.appPalette`:

```dart
final palette = context.appPalette;
Text('Status', style: TextStyle(color: palette.textSecondary));
```

## Reduce effects

`GlassConfig` lowers or disables backdrop blur. Reduced motion from `MediaQuery.disableAnimationsOf(context)` is respected automatically by the reusable background and animation widgets.

```dart
Theme(
  data: Theme.of(context).copyWith(
    extensions: [
      context.appPalette,
      const GlassConfig(reduceEffects: true),
    ],
  ),
  child: const MyScreen(),
);
```

## Glass containers

Use `GlassContainer` for bounded panels and keep it outside long scroll lists. It uses a `RepaintBoundary` and a solid fill fallback when blur is disabled.

```dart
GlassContainer(
  padding: const EdgeInsets.all(AppSpacing.x4),
  child: const Text('Review AI output'),
);
```

Use `GlassCard` as a readable alias.

## Buttons

```dart
GlassButton(
  label: 'Analyze',
  icon: AppIcons.resume,
  onPressed: analyze,
);

const GlassButton(
  icon: Icons.mic,
  style: GlassButtonStyle.icon,
  loading: false,
);
```

## Inputs

```dart
GlassTextField(
  labelText: 'Search',
  hintText: 'Employee name',
  prefixIcon: AppIcons.search,
);
```

## AI widgets

```dart
const AIProcessingIndicator(label: 'Analyzing resume...');

const AIChatBubble(
  text: '**Recommendation**: Review the interview.',
);
```

AI chat bubbles support Markdown. User bubbles use `isUser: true`.

## States

```dart
const LoadingSkeleton(height: 72);

EmptyState(
  icon: AppIcons.resume,
  title: 'No resume analysis',
  message: 'Paste or upload a resume to begin.',
  actionLabel: 'Choose resume',
  onAction: chooseResume,
);

ErrorState(error: error, onRetry: retry);
```

## Layout

Use `ScreenScaffold`, `DashboardGrid`, `SectionHeader`, and `SplitView`.

```dart
ScreenScaffold(
  title: 'AI Reports',
  body: DashboardGrid(children: [
    StatCard(
      icon: AppIcons.report,
      label: 'Reports',
      value: 24,
      trend: 12,
    ),
  ]),
);
```

`DashboardGrid` uses 2 columns on phones, 3 on tablets, and 4 on expanded screens.

## Icons

Use `AppIcons` for semantic, Phosphor-based icons. Do not mix icon families in new screens.

```dart
Icon(AppIcons.aiAssistant, size: 24);
```

## Dialogs, bottom sheets, and snackbar

```dart
showGlassDialog(
  context,
  title: 'Confirm save',
  content: const Text('The AI proposal will be saved.'),
  actions: [
    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
  ],
);

showGlassSnackbar(context, message: 'Saved', icon: AppIcons.success);
```

## Performance

- Wrap glass surfaces in `RepaintBoundary` (provided by `GlassContainer`).
- Do not use `BackdropFilter` inside scrolling list items.
- Keep at most two backdrop layers visible per screen.
- Omit ambient blobs under reduced motion or low-end configuration.
- Use solid fills for dense lists and stat grids.

## Showcase

In debug builds open `/ui-showcase`. It shows the theme, fields, buttons, chips, badges, chat bubbles, processing indicator, loading skeleton, and empty state.

## Real-device verification

Mid-range Android 60 fps, iOS, text scaling, keyboard overflow, and live microphone/scanner behavior remain to be verified on physical devices.
