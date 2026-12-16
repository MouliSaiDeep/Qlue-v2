import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'illustrated_state.dart';

class StartInterviewPrompt extends StatelessWidget {
  const StartInterviewPrompt({super.key, required this.description});

  final String description;

  @override
  Widget build(BuildContext context) {
    return CenteredStateSliver(
      bottomPadding: 72 + MediaQuery.paddingOf(context).bottom,
      child: IllustratedState(
        asset: 'assets/images/interview_invite_mascot.webp',
        title: 'Ready for your first interview?',
        description: description,
        actionLabel: 'Start an Interview',
        actionIcon: Icons.mic_none_rounded,
        onAction: () => context.go('/practice'),
      ),
    );
  }
}
