/*

  Taminations Square Dance Animations
  Copyright (C) 2026 Brad Christie

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <http://www.gnu.org/licenses/>.

*/

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum VoiceEvent {
  /// More words, or revised words, in the current session
  partial,
  /// The speaker paused briefly
  pause,
  /// The speaker has been quiet for a while
  longPause,
  /// The recognition session ended; the next one starts from empty text
  sessionEnd
}

/// Continuous voice input for the sequencer.
///
/// The microphone stays on until [stop] is called.  One recognition session
/// is kept open for as long as the platform allows; [onSpeech] receives
/// the whole transcript of the session so far each time it changes, when
/// the speaker pauses, and when the session ends.  The listener decides
/// which words it has already used.  When the platform ends a session
/// (browsers do after a time or a long silence) a new one is started.
class VoiceInput extends ChangeNotifier {

  final void Function(String sessionText, VoiceEvent event) onSpeech;
  final Duration pause;
  final Duration longPause;
  /// Phrases to bias recognition towards (used on iOS and macOS).
  final List<String> contextualPhrases;

  VoiceInput({required this.onSpeech,
              this.pause = const Duration(milliseconds: 700),
              this.longPause = const Duration(milliseconds: 2500),
              this.contextualPhrases = const []});

  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  bool _available = false;
  bool _wanted = false;
  bool _disposed = false;
  bool _sessionEnded = true;
  Timer? _pauseTimer;
  Timer? _longPauseTimer;
  Timer? _restartTimer;
  int _failedStarts = 0;
  //  Times a session ended without hearing anything, to detect a loop
  final List<DateTime> _emptySessions = [];
  bool _heardThisSession = false;

  /// Transcript of the current session.
  String sessionText = '';

  /// Last error that stopped listening, for display.
  String? error;

  /// True while the user wants the microphone on.
  bool get isOn => _wanted;

  /// Turn listening on or off.  Returns false if speech recognition
  /// is not available.
  Future<bool> toggle() async {
    if (_wanted) {
      stop();
      return true;
    }
    return start();
  }

  Future<bool> start() async {
    error = null;
    if (!_initialized) {
      _initialized = true;
      try {
        _available = await _speech.initialize(
            onStatus: _onStatus, onError: _onError);
      } catch (e) {
        _available = false;
      }
    }
    if (!_available) {
      _notify();
      return false;
    }
    _wanted = true;
    _emptySessions.clear();
    _failedStarts = 0;
    await _listen();
    _notify();
    return true;
  }

  void stop() {
    _wanted = false;
    _pauseTimer?.cancel();
    _restartTimer?.cancel();
    _endSession();
    _speech.stop();
    _notify();
  }

  Future<void> _listen() async {
    if (!_wanted || _disposed) return;
    if (_speech.isListening) return;
    sessionText = '';
    _heardThisSession = false;
    _sessionEnded = false;
    try {
      await _speech.listen(
          onResult: _onResult,
          listenOptions: SpeechListenOptions(
              partialResults: true,
              listenMode: ListenMode.dictation,
              cancelOnError: false,
              autoPunctuation: false,
              listenFor: const Duration(minutes: 5),
              pauseFor: const Duration(seconds: 30),
              contextualPhrases: contextualPhrases.isEmpty ? null : contextualPhrases));
      _failedStarts = 0;
    } catch (e) {
      //  Most likely the previous session has not finished closing.
      //  Try again shortly rather than giving up.
      _sessionEnded = true;
      _failedStarts++;
      if (_failedStarts <= 5)
        _scheduleRestart(Duration(milliseconds: 300 * _failedStarts));
      else {
        error = 'Unable to start listening: $e';
        _wanted = false;
      }
    }
    _notify();
  }

  void _scheduleRestart(Duration delay) {
    _restartTimer?.cancel();
    _restartTimer = Timer(delay, () {
      if (_wanted && !_speech.isListening) _listen();
    });
  }

  void _onResult(SpeechRecognitionResult result) {
    if (!_wanted || _sessionEnded) return;
    final text = result.recognizedWords.trim();
    if (text.isEmpty || text == sessionText) return;
    sessionText = text;
    _heardThisSession = true;
    onSpeech(sessionText, VoiceEvent.partial);
    _notify();
    _pauseTimer?.cancel();
    _longPauseTimer?.cancel();
    _pauseTimer = Timer(pause, () {
      if (_wanted && !_sessionEnded) onSpeech(sessionText, VoiceEvent.pause);
    });
    _longPauseTimer = Timer(longPause, () {
      if (_wanted && !_sessionEnded) onSpeech(sessionText, VoiceEvent.longPause);
    });
  }

  //  Deliver the end of the current session once
  void _endSession() {
    if (_sessionEnded) return;
    _sessionEnded = true;
    _pauseTimer?.cancel();
    _longPauseTimer?.cancel();
    if (sessionText.isNotEmpty) onSpeech(sessionText, VoiceEvent.sessionEnd);
    sessionText = '';
  }

  void _onStatus(String status) {
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      _endSession();
      if (_wanted) {
        //  Guard against a loop of sessions that end at once, hearing nothing
        if (!_heardThisSession) {
          final now = DateTime.now();
          _emptySessions.removeWhere((t) => now.difference(t) > Duration(seconds: 10));
          _emptySessions.add(now);
          if (_emptySessions.length > 8) {
            error = 'Speech recognition keeps stopping.';
            _wanted = false;
            _notify();
            return;
          }
        }
        _heardThisSession = false;
        //  Start the next session once this one has fully closed
        _scheduleRestart(const Duration(milliseconds: 250));
      }
    }
    _notify();
  }

  void _onError(SpeechRecognitionError e) {
    //  Errors that mean we will never be able to listen
    const permanent = {'error_permission', 'not-allowed',
      'service-not-allowed', 'audio-capture', 'not supported',
      'speech_not_supported', 'error_audio_error'};
    if (permanent.contains(e.errorMsg)) {
      _wanted = false;
      error = e.errorMsg.contains('allowed') || e.errorMsg.contains('permission')
          ? 'Microphone access was refused.'
          : 'Speech recognition is not available (${e.errorMsg}).';
    }
    //  Others, like 'no-speech' or 'network', end the session and
    //  _onStatus starts a new one
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _wanted = false;
    _pauseTimer?.cancel();
    _longPauseTimer?.cancel();
    _restartTimer?.cancel();
    _speech.cancel();
    super.dispose();
  }

}
