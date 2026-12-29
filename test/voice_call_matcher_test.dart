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

import 'package:taminations/call_index.dart';
import 'package:taminations/formation.dart';
import 'package:taminations/sequencer/call_context.dart';
import 'package:taminations/sequencer/call_error.dart';
import 'package:taminations/sequencer/calls/coded_call.dart';
import 'package:taminations/sequencer/calls/xml_call.dart';
import 'package:taminations/sequencer/call_segmenter.dart';
import 'package:taminations/sequencer/normalize_call.dart';
import 'package:taminations/sequencer/voice_call_matcher.dart';
import 'package:taminations/sequencer/words.dart';
import 'package:test/test.dart';
import 'package:taminations/extensions.dart';

/// Run one call on [ctx] the way the sequencer does.
/// Returns the new context, or throws CallError.
CallContext perform(CallContext ctx, String call) {
  var cctx = CallContext.fromContext(ctx);
  cctx.allActive();
  cctx.interpretCall(call);
  cctx.performCall(tryDoYourPart: true);
  if (!cctx.callname.contains('(move in|step|gnat|back\\s*(up|away))'.ri))
    cctx.adjustForSquaredSetConvention();
  cctx.checkCenters();
  final firstCall = cctx.callstack.first;
  cctx.animateToEnd();
  if (cctx.callstack.length > 1 ||
      firstCall is CodedCall ||
      (firstCall is XMLCall && !firstCall.found)) {
    cctx.matchStandardFormation();
  }
  if (cctx.isCollision())
    throw CallError('Unable to calculate valid animation.');
  cctx.appendToSource();
  return cctx;
}

/// Simulate voice input: try each candidate until the sequencer accepts one.
/// Returns (new context, call name) or throws the last CallError.
(CallContext, String) hear(VoiceCallMatcher m, CallContext ctx, String heard) {
  CallError? lastError;
  for (var c in m.candidates(heard)) {
    try {
      final next = perform(ctx, c);
      return (next, next.callname.trim());
    } on CallError catch (e) {
      lastError = e;
    }
  }
  throw lastError ?? CallError('nothing to try');
}

void main() {

  Words.init();
  final matcher = VoiceCallMatcher([
    ...Words.words,
    for (var e in callIndex) e.title
  ]);

  group('text clean-up', () {
    test('dosado spellings', () {
      for (var heard in ['dosey doe', 'do si do', 'do-si-do', 'doe see doe',
                         'dosie doe', 'do sa do', 'Dosado'])
        expect(matcher.candidates(heard).first, 'dosado', reason: heard);
    });
    test('allemande spellings, but not alamo', () {
      expect(matcher.candidates('alamand left').first, 'allemande left');
      expect(matcher.candidates('allemand left').first, 'allemande left');
      expect(matcher.candidates('alamo style').first, 'alamo style');
    });
    test('common mis-hearings of call names', () {
      expect(matcher.candidates('heads start through').first, 'heads star thru');
      expect(matcher.candidates('sides stars thru').first, 'sides star thru');
      expect(matcher.candidates('box the knack').first, 'box the gnat');
      //  "start" elsewhere is left alone
      expect(matcher.candidates('heads start split two').first, 'heads start split two');
    });
    test('through becomes thru', () {
      expect(matcher.candidates('swing through').first, 'swing thru');
      expect(matcher.candidates('Right and left threw').first, 'right and left thru');
    });
    test('number homophones become extra candidates', () {
      final c = matcher.candidates('heads square through for');
      expect(c, contains('heads square thru 4'));
      expect(c.first, 'heads square thru for');
    });
    test('fillers are dropped', () {
      expect(matcher.candidates('and now heads square thru four please').first,
          'heads square thru four');
    });
    test('close mis-spellings are corrected', () {
      expect(matcher.correctWord('circulat'), 'circulate');
      expect(matcher.correctWord('flutterweel'), 'flutterwheel');
      expect(matcher.correctWord('heads'), 'heads');
      //  Short words are left alone
      expect(matcher.correctWord('tap'), 'tap');
    });
    test('voice commands', () {
      expect(VoiceCallMatcher.command('Undo'), 'undo');
      expect(VoiceCallMatcher.command('scratch that'), 'undo');
      expect(VoiceCallMatcher.command('start over'), 'reset');
      expect(VoiceCallMatcher.command('Play'), 'play');
      expect(VoiceCallMatcher.command('and go'), 'play');
      expect(VoiceCallMatcher.command('stop'), 'pause');
      expect(VoiceCallMatcher.command('wait please'), 'pause');
      expect(VoiceCallMatcher.command('next'), 'next');
      expect(VoiceCallMatcher.command('step back'), 'previous');
      expect(VoiceCallMatcher.command('from the top'), 'replay');
      expect(VoiceCallMatcher.command('heads square thru'), isNull);
      //  Calls that start with a command word are not commands
      expect(VoiceCallMatcher.command('stop the clock'), isNull);
    });
    test('background speech around a call is trimmed', () {
      expect(matcher.trimUnknownEdges('yeah heads square thru 4 i think'),
          'heads square thru 4');
      expect(matcher.candidates('so like heads square through four you know'),
          contains('heads square thru four'));
    });
    test('filler words anywhere', () {
      expect(VoiceCallMatcher.removeFillers('heads um square thru uh four'),
          'heads square thru four');
      expect(VoiceCallMatcher.removeFillers('hi dosey doe'), 'dosey doe');
      expect(matcher.candidates('okay heads um square through for'),
          contains('heads square thru 4'));
      expect(matcher.candidates('hi dosey doe'), contains('dosado'));
      //  The unchanged phrase is still tried first
      expect(matcher.candidates('ah so').first, 'ah so');
    });
    test('mostly non-call speech scores low', () {
      expect(matcher.callLikeness('did you see the game last night'), lessThan(0.5));
      expect(matcher.callLikeness('hi how are you'), lessThan(0.5));
      expect(matcher.callLikeness('um'), 0.0);
      expect(matcher.callLikeness('heads square thru four'), 1.0);
      expect(matcher.callLikeness('um heads uh square through four'), 1.0);
      expect(matcher.callLikeness('dosey doe'), 1.0);
    });
    test('levenshtein', () {
      expect(VoiceCallMatcher.levenshtein('kitten', 'sitting'), 3);
      expect(VoiceCallMatcher.levenshtein('thru', 'thru'), 0);
    });
  });

  group('heard by the sequencer', () {
    late CallContext ctx;
    setUp(() {
      ctx = CallContext.fromFormation(Formation('Static Square'));
    });

    test('Heads Square Thru four, as heard', () {
      for (var heard in ['heads square through four', 'heads square thru for',
                         'Heads square through 4', 'and heads square thru four']) {
        final (_, name) = hear(matcher, ctx, heard);
        expect(name.lc, contains('square thru'), reason: heard);
        expect(name.lc, matches(RegExp(r'\b(4|four)\b')), reason: heard);
      }
    });

    test('calls with fillers, as heard', () {
      for (var (heard, expected) in [
          ('heads um square through four', 'square thru'),
          ('uh sides square through four', 'square thru'),
          ('hi okay heads uh square thru four', 'square thru')]) {
        final (_, name) = hear(matcher, ctx, heard);
        expect(name.lc, contains(expected), reason: heard);
      }
    });

    test('a short sequence with mis-hearings', () {
      final heardCalls = [
        ('heads square through four', 'square thru'),
        ('dosey doe', 'dosado'),
        ('right and left threw', 'right and left thru'),
        ('pass the ocean', 'pass the ocean'),
        ('swing threw', 'swing thru'),
      ];
      for (var (heard, expected) in heardCalls) {
        final (next, name) = hear(matcher, ctx, heard);
        expect(name.lc, contains(expected), reason: heard);
        ctx = next;
      }
    });

    test('an impossible call is still refused', () {
      //  Swing Thru needs a wave, not a static square
      expect(() => hear(matcher, ctx, 'swing through'), throwsA(isA<CallError>()));
    });

    test('nonsense is refused', () {
      expect(() => hear(matcher, ctx, 'what time is dinner'),
          throwsA(isA<CallError>()));
    });
  });


  group('continuous speech', () {
    final segmenter = CallSegmenter([
      ...Words.normalizedCallIndex.keys,
      for (var e in callIndex) e.title.norm
    ], commands: VoiceCallMatcher.commandPhrases);
    List<String> split(String heard) =>
        segmenter.segment(matcher.prepareStream(heard)).segments.map((s) => s.toString()).toList();

    test('"start thru" in a stream', () {
      expect(split('heads start through heads california twirl'),
          ['[heads star thru]', '[heads california twirl]']);
    });
    test('run-on calls are split', () {
      expect(split('heads square through four dosey doe right and left threw swing thru'),
          ['[heads square thru four]', '[dosado]', '[right and left thru]', '[swing thru]']);
    });
    test('fillers and commands in the stream', () {
      expect(split('um heads square thru four uh stop next dosado'),
          ['[heads square thru four]', '<pause>', '<next>', '[dosado]']);
    });
    test('the last call may still grow', () {
      //  "Swing" is a call, but it is the last segment so the input line
      //  holds it back until more words or a pause; then "thru" extends it.
      expect(split('pass the ocean swing'), ['[pass the ocean]', '[swing]']);
      expect(split('pass the ocean swing thru'), ['[pass the ocean]', '[swing thru]']);
      expect(split('heads square thru'), ['[heads square thru]']);
      expect(split('heads square thru four'), ['[heads square thru four]']);
    });
    test('a call is not cut short while it may still grow', () {
      //  While talking: "bend" is a call, but "bend the" may become "bend the line"
      final talking = segmenter.segment(matcher.prepareStream('boys run bend the'));
      expect(talking.segments.map((s) => s.text), ['boys run']);
      expect(split('boys run bend the line'), ['[boys run]', '[bend the line]']);
      //  After a pause, the best complete call is taken
      final paused = segmenter.segment(matcher.prepareStream('boys run bend'), complete: true);
      expect(paused.segments.map((s) => s.text), ['boys run', 'bend']);
    });
    test('a long stream is danced call by call', () {
      var ctx = CallContext.fromFormation(Formation('Static Square'));
      final heard = 'heads square through four dosey doe right and left threw '
          'pass the ocean swing through boys run bend the line';
      final segs = segmenter.segment(matcher.prepareStream(heard)).segments;
      expect(segs.length, 7);
      for (var seg in segs) {
        final (next, _) = hear(matcher, ctx, seg.text);
        ctx = next;
      }
    });
  });

}
