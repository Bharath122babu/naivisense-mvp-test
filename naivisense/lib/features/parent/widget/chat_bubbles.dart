import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/data/models/chat_message.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessageModel message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    final screenWidth = MediaQuery.of(context).size.width;

    // Responsive breakpoints
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth >= 600 && screenWidth < 1024;

    // Responsive bubble widths
    final maxBubbleWidth = isMobile
        ? screenWidth * 0.78
        : isTablet
        ? screenWidth * 0.65
        : 600.0;

    // Responsive spacing
    final horizontalPadding = isMobile ? 14.0 : 16.0;
    final verticalPadding = isMobile ? 10.0 : 12.0;
    final marginBottom = isMobile ? 12.0 : 16.0;
    final textFontSize = isMobile ? 14.0 : 15.0;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: marginBottom),

        constraints: BoxConstraints(maxWidth: maxBubbleWidth),

        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: verticalPadding,
        ),

        decoration: BoxDecoration(
          color: isUser ? AppColors.primaryBlue : AppColors.surface,

          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),

            bottomLeft: isUser
                ? const Radius.circular(18)
                : const Radius.circular(4),

            bottomRight: isUser
                ? const Radius.circular(4)
                : const Radius.circular(18),
          ),

          border: isUser ? null : Border.all(color: AppColors.divider),
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              message.content,

              style: TextStyle(
                fontSize: textFontSize,
                height: 1.5,
                color: isUser ? Colors.white : AppColors.textPrimary,
              ),
            ),
            if (!isUser && message.contextSources.isNotEmpty)
              Material(
                color: AppColors.surface,
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text(
                    'Records supplied to AI',
                    style: TextStyle(fontSize: 12),
                  ),
                  children: message.contextSources
                      .map(
                        (s) => Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              s,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            if (!isUser && message.notice != null)
              Text(
                message.notice!,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    // Responsive breakpoints
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth >= 600 && screenWidth < 1024;

    // Responsive sizing
    final horizontalPadding = isMobile ? 14.0 : 16.0;
    final verticalPadding = isMobile ? 12.0 : 14.0;
    final marginBottom = isMobile ? 12.0 : 16.0;
    final dotSpacing = isMobile ? 4.0 : 6.0;

    // Match message bubble width behavior
    final maxBubbleWidth = isMobile
        ? screenWidth * 0.78
        : isTablet
        ? screenWidth * 0.65
        : 600.0;

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        child: Container(
          margin: EdgeInsets.only(bottom: marginBottom),
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: verticalPadding,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
            ),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ChatDot(delay: 0),
              SizedBox(width: dotSpacing),
              const ChatDot(delay: 150),
              SizedBox(width: dotSpacing),
              const ChatDot(delay: 300),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatDot extends StatefulWidget {
  final int delay;

  const ChatDot({required this.delay});

  @override
  State<ChatDot> createState() => _DotState();
}

class ChatDotState extends State<ChatDot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _ctrl.repeat(reverse: true);
      }
    });

    _anim = Tween<double>(begin: 0.3, end: 1.0).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    // Responsive dot size
    final dotSize = screenWidth < 600 ? 8.0 : 10.0;

    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        return Opacity(
          opacity: _anim.value,
          child: Container(
            width: dotSize,
            height: dotSize,
            decoration: const BoxDecoration(
              color: AppColors.textSecondary,
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
