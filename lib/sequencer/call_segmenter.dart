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

import 'normalize_call.dart';

/// One piece of a spoken stream: a call or a command.
class Segment {
  final String text;
  /// Word positions [start, end) in the list that was segmented.
  final int start, end;
  final bool isCommand;
  Segment(this.text, this.start, this.end, {this.isCommand = false});
  @override
  String toString() => isCommand ? '<$text>' : '[$text]';
}

/// Result of segmenting a stream of words.
class Segmentation {
  /// Complete calls and commands, in order.
  final List<Segment> segments;
  /// Index of the first word that could not be placed in a segment yet.
  /// Everything from here on is either still being spoken or not understood.
  final int stoppedAt;
  Segmentation(this.segments, this.stoppedAt);
}

/// Splits continuous speech ("heads square thru four dosado swing thru")
/// into separate calls, using the known call names.
///
/// A call is: optional designators (heads, sides, centers, ...), then the
/// longest known call name, then optional trailing numbers or fractions
/// ("four", "1/2", "twice").  The sequencer still decides whether each
/// piece is valid; this only finds the boundaries.
class CallSegmenter {

  /// Normalized call names, as produced by normalizeCall, lower case.
  final Set<String> callKeys;
  /// Phrases that are voice commands, mapped to the command.
  final Map<String, String> commands;
  final int maxCallWords;

  /// Every leading part of every call name, to tell whether words still
  /// being spoken could become a longer call ("bend the" -> "bend the line").
  final Set<String> _prefixes;

  CallSegmenter(Iterable<String> keys, {this.commands = const {}, this.maxCallWords = 8})
      : callKeys = keys.map((k) => k.toLowerCase()).toSet(),
        _prefixes = {
          for (var k in keys.map((k) => k.toLowerCase()))
            for (var n = 1; n < k.length; n++) k.substring(0, n)
        };

  static const designators = {
    'heads', 'head', 'sides', 'side', 'centers', 'center', 'ends', 'end',
    'boys', 'boy', 'girls', 'girl', 'men', 'ladies', 'beaus', 'belles',
    'leaders', 'leads', 'trailers', 'trails', 'points', 'outsides', 'insides',
    'everybody', 'everyone', 'very', 'all', 'others', 'couples',
  };

  static final _numberish = RegExp(
      r'^([0-9]+(/[0-9]+)?|one|two|three|four|five|six|seven|eight|half|'
      r'quarter|quarters|twice|times|once)$');

  bool isCall(List<String> words) =>
      callKeys.contains(normalizeCall(words.join(' ')).toLowerCase());

  /// Longest command phrase starting at [i], as (end index, command).
  (int, String)? _commandAt(List<String> words, int i) {
    for (var e = (i + 4).clamp(0, words.length); e > i; e--) {
      final cmd = commands[words.sublist(i, e).join(' ')];
      if (cmd != null) return (e, cmd);
    }
    return null;
  }

  /// True if [words] are the start of some longer call name.
  bool couldGrow(List<String> words) =>
      _prefixes.contains(normalizeCall(words.join(' ')).toLowerCase());

  /// Split [words] into calls and commands.  Unless [complete] (the speaker
  /// has paused), stop before a call whose words could still grow into a
  /// longer call name.
  Segmentation segment(List<String> words, {bool complete = false}) {
    final segments = <Segment>[];
    var i = 0;
    while (i < words.length) {
      //  Designators first
      var j = i;
      while (j < words.length && designators.contains(words[j])) j++;
      //  Longest known call name
      var best = -1;
      for (var e = j + 1; e <= words.length && e <= j + maxCallWords; e++)
        if (isCall(words.sublist(j, e))) best = e;
      //  A command, if no call starts here
      if (best < 0 && j == i) {
        final cmd = _commandAt(words, i);
        if (cmd != null) {
          segments.add(Segment(cmd.$2, i, cmd.$1, isCommand: true));
          i = cmd.$1;
          continue;
        }
      }
      if (best < 0) break;
      //  Still being spoken?  e.g. "bend the" may become "bend the line"
      if (!complete && best < words.length &&
          couldGrow(words.sublist(j, (j + maxCallWords).clamp(0, words.length))))
        break;
      //  Trailing numbers and fractions belong to the call
      while (best < words.length && _numberish.hasMatch(words[best])) best++;
      segments.add(Segment(words.sublist(i, best).join(' '), i, best));
      i = best;
    }
    return Segmentation(segments, i);
  }
}
