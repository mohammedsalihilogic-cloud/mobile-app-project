import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../theme/app_theme.dart';

class AIProcessingIndicator extends StatefulWidget {
  final String label;
  const AIProcessingIndicator({super.key, this.label = 'AI processing...'});

  @override
  State<AIProcessingIndicator> createState() => _AIProcessingIndicatorState();
}

class _AIProcessingIndicatorState extends State<AIProcessingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final scale = reduceMotion ? 1.0 : 0.92 + (_controller.value * 0.16);
        return Transform.scale(
          scale: scale,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [palette.primary, palette.accent],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: palette.primary.withValues(alpha: 0.28),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_awesome, color: AppColors.surface),
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(widget.label),
            ],
          ),
        );
      },
    );
  }
}

class AIChatBubble extends StatelessWidget {
  final String text;
  final bool isUser;
  final bool isTyping;
  final bool streaming;

  const AIChatBubble({
    super.key,
    required this.text,
    this.isUser = false,
    this.isTyping = false,
    this.streaming = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Container(
          decoration: BoxDecoration(
            color: isUser ? palette.primary : const Color(0xE0FFFFFF),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(22),
              topRight: const Radius.circular(22),
              bottomLeft: Radius.circular(isUser ? 22 : 6),
              bottomRight: Radius.circular(isUser ? 6 : 22),
            ),
            border: isUser ? null : Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x162457D6),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x4,
            vertical: AppSpacing.x3,
          ),
          child: isTyping
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: palette.primary.withValues(alpha: .14),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        size: 17,
                        color: palette.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TypingDots(color: palette.textSecondary),
                  ],
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration:
                      streaming && !MediaQuery.disableAnimationsOf(context)
                      ? const Duration(milliseconds: 600)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  builder: (context, progress, _) {
                    final visibleLength = streaming
                        ? (text.length * progress).round().clamp(0, text.length)
                        : text.length;
                    final visibleText = text.substring(0, visibleLength);
                    return isUser
                        ? Text(
                            visibleText,
                            style: const TextStyle(color: AppColors.surface),
                          )
                        : MarkdownBody(data: visibleText, selectable: true);
                  },
                ),
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  final Color color;
  const _TypingDots({required this.color});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text('•••', style: TextStyle(color: widget.color));
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (index) {
          final phase = (_controller.value - (index * 0.16)).clamp(0.0, 1.0);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Transform.translate(
              offset: Offset(0, -5 * (1 - (phase - 0.5).abs() * 2)),
              child: CircleAvatar(radius: 3, backgroundColor: widget.color),
            ),
          );
        }),
      ),
    );
  }
}
