import 'package:flutter/material.dart';
import '../../features/interview/providers/interview_provider.dart';

/// Answering/recovery require no taps. Replay is optional after reconciliation.
/// The interview screen retains its separate End control.
class InterviewRecoveryControls extends StatelessWidget {
  const InterviewRecoveryControls({super.key, required this.provider});
  final InterviewProvider provider;

  static final TextStyle _hintStyle = TextStyle(
    fontSize: 11.5,
    color: Colors.white.withValues(alpha: 0.42),
    height: 1.35,
  );

  static final TextStyle _phaseStyle = TextStyle(
    fontSize: 12,
    fontFamily: 'monospace',
    fontWeight: FontWeight.w600,
    letterSpacing: 1.2,
    color: Colors.white.withValues(alpha: 0.55),
    height: 1.35,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (provider.recordingNotice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  provider.recordingNotice!,
                  style: _hintStyle,
                  textAlign: TextAlign.center,
                ),
              ),
            if (provider.replayQuestionAvailable)
              TextButton.icon(
                key: const Key('replay-question'),
                onPressed: provider.canReplayQuestion
                    ? provider.replayQuestion
                    : null,
                icon: const Icon(Icons.replay, color: Colors.white),
                label: const Text(
                  'Replay question',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            if (provider.currentPhase == InterviewPhase.processing)
              Text(
                provider.isFinalizingTranscript
                    ? 'Finishing your transcript…'
                    : 'Preparing your next response…',
                style: _phaseStyle,
                textAlign: TextAlign.center,
              ),
            if (provider.currentPhase == InterviewPhase.reconnecting)
              Text(
                'Reconnecting to your interview…',
                style: _phaseStyle,
                textAlign: TextAlign.center,
              ),
            if (provider.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  provider.errorMessage!,
                  key: const Key('interview-error'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.orangeAccent,
                    height: 1.35,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            if (provider.currentPhase == InterviewPhase.listening)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Speak naturally. Pauses under 4 seconds stay in your answer; 4 seconds of silence submits it.',
                  style: _hintStyle,
                  textAlign: TextAlign.center,
                ),
              ),
            if (provider.currentPhase == InterviewPhase.listening &&
                !provider.isListening &&
                provider.isPreparingVoice)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Preparing voice service… Your microphone stays off until it is ready.',
                  style: _hintStyle,
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
