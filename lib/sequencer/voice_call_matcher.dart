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

import 'dart:math';

/// Turns what a speech recognizer heard into text the sequencer can
/// interpret.
///
/// Speech recognizers are not tuned for square dance terms, so they
/// return things like "dosey doe", "heads square through for" or
/// "swing threw".  This class does not decide what is a valid call -
/// the sequencer does that.  It only produces an ordered list of
/// plausible spellings to try, best guess first.
///
/// Pure Dart (no Flutter imports) so it can be unit tested quickly.
class VoiceCallMatcher {

  /// Lower-case words that are considered correctly recognized.
  final Set<String> vocabulary;

  VoiceCallMatcher(Iterable<String> words)
      : vocabulary = {
          for (var w in words) ..._splitWords(w.toLowerCase()),
          ..._extraWords,
          //  So spelling correction never turns a command into a call word
          for (var c in commandPhrases.keys) ..._splitWords(c),
        };

  /// Words used in calls that are not part of any call title:
  /// designators, numbers and connecting words.
  static const _extraWords = {
    'heads', 'head', 'sides', 'side', 'centers', 'center', 'ends', 'end',
    'boys', 'boy', 'girls', 'girl', 'men', 'man', 'ladies', 'lady',
    'beaus', 'belles', 'leaders', 'leads', 'lead', 'trailers', 'trails',
    'points', 'outsides', 'outside', 'insides', 'inside', 'others',
    'everybody', 'everyone', 'all', 'couples', 'couple', 'dancers', 'very',
    'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
    'once', 'twice', 'half', 'quarter', 'quarters', 'and', 'a', 'the',
    'to', 'your', 'by', 'of', 'with', 'from', 'go', 'then', 'left', 'right',
  };

  /// Leading and trailing words that callers say but are not part of calls.
  static final _leadingFillers = RegExp(
      r'^((and|now|then|okay|ok|um|uh|so|next|alright|all right)\s+)+');
  static final _trailingFillers = RegExp(r'(\s+(please|now))+$');

  /// Filler words and greetings that can appear anywhere in speech.
  /// Removing them is only tried as an extra candidate, so a real call
  /// that contains one (e.g. "Ah So") still works.
  static final _fillers = RegExp(
      r'\b(u+m+|u+h+|e+r+m*|a+h+|h+m+|m+h*m+|hi|hey|hello|like|okay|ok|alright|'
      r'all right|so|well|yeah|yes|oh|you know|i mean|let s see|lets see|let me see|'
      r'i guess|i think|actually|basically|and then|then|now)\b');

  /// Phrase-level rewrites of common mis-hearings, applied in order.
  static final List<(RegExp, String)> _phraseRules = [
    (RegExp(r'\bdo[\s-]?(si|see|sa|c|z)[\s-]?(do|doe|dough)\b'), 'dosado'),
    (RegExp(r'\bdo(e|h)?[\s-](si|see|sa)[\s-](do|doe|dough|doh)\b'), 'dosado'),
    (RegExp(r'\bdos(e|ey|ie|i|y|a)?[\s-]?(do|doe|dough)\b'), 'dosado'),
    (RegExp(r'\bdos a dos\b'), 'dosado'),
    (RegExp(r'\b(al+[ae]m[ae]n(d|de|t)?|al+[ae]mon(d|de)?|ala mand|allah? mand)\b'), 'allemande'),
    (RegExp(r'\b(through|threw|thro|thew)\b'), 'thru'),
    (RegExp(r'\b(promin[ae]de?|promenaid|promenad)\b'), 'promenade'),
    (RegExp(r'\b(sasha|sashe|sachet|sashae)\b'), 'sashay'),
    (RegExp(r'\b(bows|bose|beau s|bo s)\b'), 'beaus'),
    (RegExp(r'\b(bells|belle s)\b'), 'belles'),
    (RegExp(r'\bsize\b'), 'sides'),
    (RegExp(r'\b(acey|ac|ace e|ace he|a c) (deuce|ducey|duecey|deucy|deuc?ey|juicy)\b'), 'acey deucey'),
    (RegExp(r'\byou turn back\b'), 'u turn back'),
    (RegExp(r'\bwheel(ing| in| an)? deal\b'), 'wheel and deal'),
    (RegExp(r'\bdo pa so\b'), 'do paso'),
    (RegExp(r'\bscoot bag\b'), 'scoot back'),
    //  "star thru" is often heard as "start thru"; "start" before "thru"
    //  is never part of a real call
    (RegExp(r'\b(start|stars|starr|starred) thru\b'), 'star thru'),
    (RegExp(r'\bbox the (nat|knat|knack|gnats|net|knot)\b'), 'box the gnat'),
  ];

  /// Number homophones.  These are only safe in certain positions,
  /// so they produce extra candidates rather than replacing the text.
  static final List<(RegExp, String)> _numberRules = [
    (RegExp(r'\b(thru|circulate|hinge|times?|turn) (for|fore)\b'), r'$1 4'),
    (RegExp(r'\b(thru|circulate|hinge|times?|turn) (to|too|tu)\b'), r'$1 2'),
    (RegExp(r'\b(thru|circulate|hinge|times?|turn) (won)\b'), r'$1 1'),
    (RegExp(r'\b(thru|circulate|hinge|times?|turn) (tree|free)\b'), r'$1 3'),
    (RegExp(r'\s(for|fore)$'), ' 4'),
    (RegExp(r'\s(to|too)$'), ' 2'),
  ];

  /// Voice commands that are not calls, as (pattern, command).
  /// Commands: undo, reset, play, pause, next, previous, replay.
  static final List<(RegExp, String)> _commands = [
    (RegExp(r'^(undo|scratch that|take that back|cancel that|oops|delete that)$'), 'undo'),
    (RegExp(r'^(reset|start over|clear (it|all|everything))$'), 'reset'),
    (RegExp(r'^(play|go|continue|resume|keep going|dance|play it)$'), 'play'),
    (RegExp(r'^(stop|pause|wait|hold|hold it|hold on|freeze)$'), 'pause'),
    (RegExp(r'^(next|step|next call|next one|step forward)$'), 'next'),
    (RegExp(r'^(previous|back|back one|previous call|step back)$'), 'previous'),
    (RegExp(r'^(replay|from the top|play it again|again|play from the (start|beginning)|play all)$'), 'replay'),
  ];

  /// Command phrases for finding commands inside continuous speech,
  /// matching [_commands].
  static const Map<String, String> commandPhrases = {
    'undo': 'undo', 'scratch that': 'undo', 'take that back': 'undo',
    'cancel that': 'undo', 'oops': 'undo', 'delete that': 'undo',
    'reset': 'reset', 'start over': 'reset',
    'play': 'play', 'go': 'play', 'continue': 'play', 'resume': 'play',
    'keep going': 'play',
    'stop': 'pause', 'pause': 'pause', 'wait': 'pause', 'hold': 'pause',
    'hold it': 'pause', 'hold on': 'pause', 'freeze': 'pause',
    'next': 'next', 'step': 'next', 'next call': 'next', 'next one': 'next',
    'previous': 'previous', 'back': 'previous', 'step back': 'previous',
    'previous call': 'previous',
    'replay': 'replay', 'from the top': 'replay', 'play it again': 'replay',
    'again': 'replay',
  };

  /// Prepare a stream of speech for splitting into calls: clean up,
  /// drop fillers, fix common mis-hearings and close misspellings.
  List<String> prepareStream(String text) {
    var t = removeFillers(clean(text));
    t = _applyPhraseRules(t);
    t = _applyPhraseRules(correctWords(t));
    t = _applyNumberRules(t);
    return t.split(' ').where((w) => w.isNotEmpty).toList();
  }

  /// Returns the command for [heard], or null if it is not a command.
  static String? command(String heard) {
    final t = clean(heard)
        .replaceFirst(_leadingFillers, '')
        .replaceAll(_trailingFillers, '');
    for (var (re, cmd) in _commands)
      if (re.hasMatch(t)) return cmd;
    return null;
  }

  /// Lower-case, strip punctuation (except / used in fractions)
  /// and collapse white space.
  static String clean(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[-_]'), ' ')
      .replaceAll(RegExp(r"'"), ' ')
      .replaceAll(RegExp(r'[^a-z0-9/ ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static Iterable<String> _splitWords(String s) =>
      clean(s).split(' ').where((w) => w.isNotEmpty);

  String _applyPhraseRules(String text) {
    var t = text;
    for (var (re, rep) in _phraseRules)
      t = t.replaceAll(re, rep);
    return t;
  }

  String _applyNumberRules(String text) {
    var t = text;
    for (var (re, rep) in _numberRules)
      t = t.replaceAllMapped(re, (m) =>
          rep.replaceAllMapped(RegExp(r'\$(\d)'), (g) => m[int.parse(g[1]!)]!));
    return t;
  }

  /// Replace each word not in the vocabulary with the closest word that is,
  /// if one is close enough.
  String correctWords(String text) =>
      text.split(' ').map(correctWord).join(' ');

  String correctWord(String word) {
    if (word.length < 4 || vocabulary.contains(word) ||
        RegExp(r'^[0-9/]+$').hasMatch(word))
      return word;
    final maxDistance = word.length >= 7 ? 2 : 1;
    String? best;
    var bestDistance = maxDistance + 1;
    for (var v in vocabulary) {
      if ((v.length - word.length).abs() > maxDistance) continue;
      final d = levenshtein(word, v, bestDistance);
      if (d < bestDistance || (d == bestDistance && best != null && v.compareTo(best) < 0)) {
        bestDistance = d;
        best = v;
      }
    }
    return (best != null && bestDistance <= maxDistance) ? best : word;
  }

  /// Ordered, de-duplicated list of texts to try in the sequencer.
  /// [alternates] are other transcriptions from the recognizer, if any,
  /// in its order of preference after [heard].
  List<String> candidates(String heard, [Iterable<String> alternates = const []]) {
    final out = <String>[];
    void add(String s) {
      s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (s.isNotEmpty && !out.contains(s)) out.add(s);
    }
    for (var text in [heard, ...alternates]) {
      final base = clean(text)
          .replaceFirst(_leadingFillers, '')
          .replaceFirst(_trailingFillers, '');
      final phrased = _applyPhraseRules(base);
      final corrected = _applyPhraseRules(correctWords(phrased));
      add(phrased);
      add(corrected);
      add(_applyNumberRules(phrased));
      add(_applyNumberRules(corrected));
      //  Background speech often adds words before or after the call
      add(_applyNumberRules(trimUnknownEdges(corrected)));
      //  Fillers anywhere: "heads um square thru four", "hi dosado"
      final unfilled = removeFillers(base);
      if (unfilled != base) {
        final p2 = _applyPhraseRules(unfilled);
        final c2 = _applyPhraseRules(correctWords(p2));
        add(p2);
        add(_applyNumberRules(p2));
        add(_applyNumberRules(c2));
        add(_applyNumberRules(trimUnknownEdges(c2)));
      }
    }
    return out;
  }

  /// Remove filler words (um, uh, hi, okay, ...) from anywhere in [text].
  static String removeFillers(String text) =>
      text.replaceAll(_fillers, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Drop words at either end that are not square dance words.
  String trimUnknownEdges(String text) {
    final words = text.split(' ');
    bool known(String w) => vocabulary.contains(w) || RegExp(r'^[0-9/]+$').hasMatch(w);
    var start = 0, end = words.length;
    while (start < end && !known(words[start])) start++;
    while (end > start && !known(words[end - 1])) end--;
    return words.sublist(start, end).join(' ');
  }

  /// How much [heard] looks like square dance calling, from 0 to 1:
  /// the fraction of its words (after dropping fillers) that are call words.
  /// Spelling correction is not applied here, since it can turn ordinary
  /// speech into call words ("last night" -> "cast eight").
  /// Low means it is probably not meant as a call (e.g. background talk).
  double callLikeness(String heard) {
    final base = removeFillers(clean(heard));
    return base.isEmpty ? 0.0 : vocabularyScore(_applyPhraseRules(base));
  }

  /// Fraction of words in [text] that are in the vocabulary.
  /// Used to rank alternates and to skip obviously non-call speech.
  double vocabularyScore(String text) {
    final words = _splitWords(text).toList();
    if (words.isEmpty) return 0.0;
    final known = words.where((w) =>
        vocabulary.contains(w) || RegExp(r'^[0-9/]+$').hasMatch(w)).length;
    return known / words.length;
  }

  /// Edit distance, giving up early once it exceeds [limit].
  static int levenshtein(String a, String b, [int limit = 1 << 30]) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    var cur = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      cur[0] = i;
      var rowMin = cur[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
        rowMin = min(rowMin, cur[j]);
      }
      if (rowMin > limit) return rowMin;
      final t = prev; prev = cur; cur = t;
    }
    return prev[b.length];
  }

}
