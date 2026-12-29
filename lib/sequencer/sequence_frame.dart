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


import 'package:auto_size_text/auto_size_text.dart';
import 'package:material_ui/material_ui.dart' as fm;
import 'package:flutter/services.dart' as fs;
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart' as pp;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../call_index.dart';
import '../common_flutter.dart';
import '../pages/calls_page.dart';
import '../pages/page.dart';
import 'call_segmenter.dart';
import 'sequencer_model.dart';
import 'voice_call_matcher.dart';
import 'voice_input.dart';
import 'words.dart';

class SequenceFrame extends fm.StatefulWidget {
  @override
  _SequenceFrameState createState() => _SequenceFrameState();
}

class _SequenceFrameState extends fm.State<SequenceFrame> {

  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener = ItemPositionsListener.create();

  @override
  fm.Widget build(fm.BuildContext context) {
    return pp.Consumer<SequencerModel>(
         builder: (context, model, child) {
           return fm.LayoutBuilder(
             builder: (context,constraints) => fm.Column(
               children: [
                 SequencerEditLine(),
                 if (!isSmallAndCompact(context))
                   fm.Expanded(
                       child: ScrollablePositionedList.builder(
                         itemScrollController: itemScrollController,
                         itemPositionsListener: itemPositionsListener,
                         itemCount: model.calls.length,
                         itemBuilder: itemBuilder,
                       )
                   ),
                 fm.Container(
                   constraints: const fm.BoxConstraints.expand(height: 1),
                     child: fm.Text(model.errorString,key: fm.Key('Error text'),style: fm.TextStyle(fontSize: 0.01)))
               ],
             ),
           );
         },
    );
  }

  //  Builder for one item of the list
  fm.Widget itemBuilder(fm.BuildContext context, int index) {
    return pp.Consumer<SequencerModel>(
        builder: (context, model, child) {
          final currentCall = model.currentCall;
          SequencerCall? call;
          try {
            call = model.calls[index];
          } on Error { call = null; };
          if (currentCall == index) {
            later(() {
              itemScrollController.scrollTo(
                  index: max(index-5, 0),
                  duration: Duration(seconds: 1),
                  curve: fm.Curves.easeInOutCubic);
            });
          }
          return fm.Container(
            decoration: fm.BoxDecoration(
                border: fm.Border(top: fm.BorderSide(width: 1, color: Color.BLACK))),
            child: fm.Material(
              color: (index == currentCall)
                  ? Color.YELLOW
                  : (call?.level?.color ?? Color.WHITE),
              child:
                  model.isComment(call?.name ?? '#')
                      ? _OneLine(call?.name ?? '','')
                      : fm.InkWell(
                      highlightColor: call?.level?.color.darker() ?? Color.WHITE,
                      onTap: () {
                        model.animateAtCall(index);
                      },
                      child: _OneLine(call?.name ?? '',call?.level?.name ?? ''))
            )
          );
        });
  }

}

class SequenceEditButtons extends fm.StatelessWidget {
  @override
  fm.Widget build(fm.BuildContext context) {
    return fm.Container(
      color: Color.FLOOR,
      child: fm.Row(
        children: [
          SequencerUndoButton(),
          SequencerResetButton(),
          SequencerCopyButton(),
          SequencerPasteButton()
        ]
      )
    );
  }
}


class SequencerEditLine extends fm.StatefulWidget {
  @override
  _SequencerEditLineState createState() => _SequencerEditLineState();
}

class _SequencerEditLineState extends fm.State<SequencerEditLine> {

  fm.TextEditingController textFieldController = fm.TextEditingController();
  final focusNode = fm.FocusNode();
  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener = ItemPositionsListener.create();
  late VoiceInput voice;
  late VoiceCallMatcher matcher;
  late CallSegmenter segmenter;

  @override
  void initState() {
    super.initState();
    if (!TamUtils.isTouchDevice)
      later(() {
        focusNode.requestFocus();
      });
    matcher = VoiceCallMatcher([
      ...Words.words,
      for (var e in callIndex) e.title
    ]);
    segmenter = CallSegmenter([
      ...Words.normalizedCallIndex.keys,
      for (var e in callIndex) e.title.norm
    ], commands: VoiceCallMatcher.commandPhrases);
    voice = VoiceInput(
        onSpeech: _onSpeech,
        contextualPhrases: _contextualPhrases());
    voice.addListener(_onVoiceChanged);
  }

  @override
  void dispose() {
    voice.removeListener(_onVoiceChanged);
    voice.dispose();
    textFieldController.dispose();
    fs.SystemChannels.textInput.invokeMethod('TextInput.hide');
    focusNode.dispose();
    super.dispose();
  }

  //  Call names to bias the recognizer towards, where supported (Apple).
  //  Apple recommends no more than 100 phrases, so use the
  //  lower levels plus the common designators.
  List<String> _contextualPhrases() => [
    'Heads', 'Sides', 'Centers', 'Ends', 'Boys', 'Girls', 'Beaus', 'Belles',
    'Leaders', 'Trailers', 'Dosado', 'Allemande', 'Thru',
    for (var e in callIndex)
      if (e.level == 'b1' || e.level == 'b2' || e.level == 'ms') e.title
  ].take(100).toList();

  void _onVoiceChanged() {
    if (!mounted) return;
    setState(() {
      if (!voice.isOn)
        pp.Provider.of<SequencerModel>(context, listen: false).queueCalls = false;
      if (voice.error != null) {
        _showMessage(voice.error!, Color.RED);
        voice.error = null;
      }
    });
  }

  void _showMessage(String message, fm.Color color) {
    later(() {
      if (!mounted) return;
      fm.ScaffoldMessenger.of(context).showSnackBar(fm.SnackBar(
          backgroundColor: color,
          duration: Duration(seconds: 3),
          content: fm.Text(message, style: GoogleFonts.roboto(fontSize: 20))));
    });
  }

  Future<void> _toggleVoice() async {
    final model = pp.Provider.of<SequencerModel>(context, listen: false);
    if (await voice.toggle()) {
      if (voice.isOn) textFieldController.clear();
      //  While dictating, new calls queue up behind the one being danced
      model.queueCalls = voice.isOn;
      _voiceNote = '';
      _pending = '';
      _consumed = 0;
      _lastSpokenCall = null;
    } else {
      _showMessage(TamUtils.platform() == 'web'
          ? 'Speech recognition is not available in this browser. '
            'Try Chrome, Edge or Safari.'
          : 'Sorry, speech recognition not available on this device.',
          Color.BLUE);
    }
  }

  //  Words of the current recognition session already turned into calls
  int _consumed = 0;
  //  Words heard but not yet placed in a call, for display
  String _pending = '';
  //  The last call entered by voice in this session, to join with a
  //  following fragment ("heads square thru" ... "four")
  String? _lastSpokenCall;
  String _bestError = '';
  //  Last command heard or phrase ignored, shown while listening
  String _voiceNote = '';

  //  Called by VoiceInput with the whole transcript of the current session
  //  each time it changes, when the speaker pauses, and when it ends.
  //  Complete calls are entered as soon as the next call starts; the last
  //  one waits for a pause, since it may still grow ("square thru" ->
  //  "square thru four").  Entered calls queue up and are danced in order.
  void _onSpeech(String sessionText, VoiceEvent event) {
    if (!mounted) return;
    final model = pp.Provider.of<SequencerModel>(context, listen: false);
    final words = matcher.prepareStream(sessionText);
    if (_consumed > words.length) _consumed = words.length;
    //  Any pause: enter the last call too.  A long pause or the end of the
    //  session: also report what could not be entered.
    final ending = event != VoiceEvent.partial;
    final giveUp = event == VoiceEvent.longPause || event == VoiceEvent.sessionEnd;
    var changed = true;
    while (changed) {
      changed = false;
      final pending = words.sublist(_consumed);
      final seg = segmenter.segment(pending, complete: ending);
      final followed = seg.stoppedAt < pending.length;
      final count = (ending || followed)
          ? seg.segments.length
          : seg.segments.length - 1;
      var advanced = 0;
      for (var k = 0; k < count; k++) {
        final s = seg.segments[k];
        if (s.isCommand) {
          _runCommand(model, s.text);
          _voiceNote = s.text;
          if (s.text == 'undo' || s.text == 'reset') _lastSpokenCall = null;
          advanced = s.end;
          continue;
        }
        if (_tryCall(model, s.text)) {
          advanced = s.end;
          continue;
        }
        //  Rejected.  Some calls take words that are not part of their
        //  name: "promenade" + "home".  Try with the next few words.
        int? extended;
        for (var e = s.end + 1; e <= pending.length && e <= s.end + 3; e++) {
          //  A designator starts the next call ("... star thru heads ...")
          if (CallSegmenter.designators.contains(pending[e - 1])) break;
          if (_tryCall(model, pending.sublist(s.start, e).join(' '))) {
            extended = e;
            break;
          }
        }
        if (extended != null) {
          advanced = extended;
          break;   //  split the rest again
        }
        //  More words may still come to complete it: wait for them
        if (!giveUp && pending.length - s.end < 3) {
          model.errorString = '';
          break;
        }
        _callFailed(model, s.text, pending.sublist(s.start).join(' '),
            allowJoin: !_startsNewCall(s.text));
        advanced = s.end;
      }
      if (advanced > 0) {
        _consumed += advanced;
        changed = true;
        continue;
      }
      //  Words that start no call
      if (seg.segments.isEmpty && pending.isNotEmpty) {
        if (ending && _enterLeftover(model, pending.join(' '), giveUp)) {
          _consumed = words.length;
        } else if (!ending && pending.length >= 5) {
          //  Still talking and they pile up: skip one
          _voiceNote = 'Ignored "${pending.first}"';
          _consumed++;
          changed = true;
        }
      }
    }
    if (event == VoiceEvent.sessionEnd) {
      _consumed = 0;
      _lastSpokenCall = null;
    }
    setState(() {
      _pending = event == VoiceEvent.sessionEnd
          ? '' : words.sublist(_consumed).join(' ');
    });
  }

  //  Enter one call; true if the sequencer accepted it
  bool _tryCall(SequencerModel model, String text) {
    if (_loadSpokenCalls(model, matcher.candidates(text), 1)) {
      _lastSpokenCall = text;
      _voiceNote = '';
      textFieldController.clear();
      return true;
    }
    return false;
  }

  //  Words that start no known call, after a pause.  Returns true if they
  //  have been dealt with (entered, ignored or reported), false to keep
  //  waiting for more words.
  bool _enterLeftover(SequencerModel model, String text, bool giveUp) {
    final command = VoiceCallMatcher.command(text);
    if (command != null) {
      _runCommand(model, command);
      _voiceNote = command;
      return true;
    }
    //  Mostly words that are not in any call: probably someone talking
    //  nearby.  Note it quietly rather than reporting an error.
    if (matcher.callLikeness(text) < 0.5) {
      _voiceNote = 'Ignored "$text"';
      return true;
    }
    //  "heads ..." starts a new call; never join it onto the previous one
    //  (the sequencer accepts "Heads Star Thru Heads")
    final startsNew = _startsNewCall(text);
    if (_tryCall(model, text) || (!startsNew && _joinWithPrevious(model, text)))
      return true;
    if (!giveUp) {
      model.errorString = '';
      return false;
    }
    _callFailed(model, text, text, allowJoin: !startsNew);
    return true;
  }

  //  True if [text] begins with a designator such as heads or boys,
  //  so it is the start of a new call rather than the end of the last one
  bool _startsNewCall(String text) =>
      CallSegmenter.designators.contains(text.split(' ').first);

  //  Maybe [text] finishes the previous call, e.g. "heads square thru",
  //  a pause, then "four"
  bool _joinWithPrevious(SequencerModel model, String text) {
    final previous = _lastSpokenCall;
    if (previous == null || model.calls.isEmpty) return false;
    final joined = '$previous $text';
    model.undoLastCall();
    if (_loadSpokenCalls(model, matcher.candidates(joined), 1)) {
      _lastSpokenCall = joined;
      _voiceNote = '';
      return true;
    }
    //  No - put the previous call back
    _loadSpokenCalls(model, matcher.candidates(previous), 1);
    return false;
  }

  //  Report a call that could not be entered
  void _callFailed(SequencerModel model, String text, String heard,
      {bool allowJoin = true}) {
    if (allowJoin && _joinWithPrevious(model, text)) return;
    _loadSpokenCalls(model, matcher.candidates(text), 1);   //  to get its error
    final error = _bestError;
    textFieldController.text = heard;
    model.errorString = error.isNotEmpty
        ? '$error  (heard "$heard")'
        : 'Not recognized: "$heard"';
    if (TamUtils.isTouchDevice)
      _showMessage(model.errorString, Color.RED);
  }

  void _runCommand(SequencerModel model, String command) {
    switch (command) {
      case 'undo': model.loadOneCall('undo');
      case 'reset': model.loadOneCall('reset');
      case 'play': model.playOrContinue();
      case 'pause': model.pausePlayback();
      case 'next': model.playNextCall();
      case 'previous': model.goToPreviousCall();
      case 'replay': model.playFromStart();
    }
  }

  String get _listeningHint => _pending.isNotEmpty
      ? _pending
      : (_voiceNote.isNotEmpty ? _voiceNote : 'Listening - say calls');

  //  Try each candidate text for one spoken phrase.  If none works as a
  //  single call, try splitting it into several calls, since callers
  //  often say more than one call without pausing.
  bool _loadSpokenCalls(SequencerModel model, List<String> candidates, int maxCalls) {
    _bestError = '';
    for (var text in candidates) {
      if (model.loadOneCall(text))
        return true;
      _rememberError(model.errorString);
    }
    if (maxCalls < 2) return false;
    //  Split the best candidate, longest first call first
    final words = MatchingText.best(candidates, matcher).split(' ');
    for (var i = words.length - 1; i >= 1; i--) {
      final first = words.sublist(0, i).join(' ');
      final rest = words.sublist(i).join(' ');
      if (matcher.vocabularyScore(first) < 1.0) continue;
      final before = model.calls.length;
      if (model.loadOneCall(first)) {
        final saved = _bestError;
        if (_loadSpokenCalls(model, matcher.candidates(rest), maxCalls - 1))
          return true;
        _bestError = saved;
        //  The rest did not work, so take back the first part
        if (model.calls.length > before)
          model.undoLastCall();
      }
    }
    return false;
  }

  //  'No animation from this formation' is more useful than 'not found'
  void _rememberError(String error) {
    if (error.isEmpty) return;
    if (_bestError.isEmpty || (_bestError.contains('not found') &&
        !error.contains('not found')))
      _bestError = error;
  }

  @override
  fm.Widget build(fm.BuildContext context) {
    return  pp.Consumer2<SequencerModel,
            VirtualKeyboardVisible>(
    builder: (context, model, virtualKeyboard, child) {

      return fm.Container(
        color: Color.WHITE,
        padding: fm.EdgeInsets.only(left: 10),
        child: fm.Row(
          children: [

            //   Accept keyboard input if web site
            //  or if user has tapped box on a device
            if (virtualKeyboard.isVisible || !TamUtils.isTouchDevice)
              fm.Expanded(
                child: fm.TextField(
                  key: fm.Key('Sequencer Input'),
                  focusNode: focusNode,
                  controller: textFieldController,
                  onTapOutside: (event) {
                    fm.FocusManager.instance.primaryFocus?.unfocus();
                  },
                  decoration: fm.InputDecoration(
                      hintText: voice.isOn ? _listeningHint : 'Enter calls',
                      hintStyle: voice.isOn && _pending.isNotEmpty
                          ? fm.TextStyle(color: fm.Colors.black54, fontStyle: fm.FontStyle.italic)
                          : null,
                      suffixIcon: fm.IconButton(
                          icon:fm.Icon(fm.Icons.clear),
                        onPressed: () => { textFieldController.clear() },
                      ),
                      errorStyle: fm.TextStyle(fontSize: 20,
                          color: model.errorString.contains('Note') ? fm.Colors.blue : fm.Colors.red),
                      errorMaxLines: 20,
                      errorText: model.errorString.isEmpty ? null : model.errorString),
                  enableSuggestions: true,
                  style: fm.TextStyle(fontSize: 24),
                  //  Code to run when user presses Enter
                  onSubmitted: (value) {
                    _sendOneLine(model, value);
                  },
                ),
              )

            //  Touch device - don't show keyboard until user
            //  taps the input line
            else
              fm.Expanded(
                  child:fm.Material(
                    color: Color.WHITE,
                    child: fm.InkWell(
                      key: fm.ValueKey('Tap to start Sequence'),
                      onTap: () {
                        setState(() {
                          virtualKeyboard.isVisible = true;
                          focusNode.requestFocus();
                        });
                      },
                      child: fm.Text(
                          voice.isOn ? _listeningHint : 'Tap mic or this space',
                          style: fm.TextStyle(fontSize: 20)),
                    ),
                  )
              ),

            //  Mic icon to do voice input
            if (TamUtils.canListen)
              fm.Tooltip(
                message: voice.isOn ? 'Stop voice input' : 'Voice input - say calls',
                child: fm.TextButton(
                    key: fm.Key('Sequencer Mic'),
                    onPressed: _toggleVoice,
                    child: fm.Icon(
                        voice.isOn ? fm.Icons.mic : fm.Icons.mic_none,
                        color: voice.isOn ? Color.RED : Color.BLACK,
                        size: 32
                    )
                ),
              )
          ]
        )
      );
    }
    );
  }

  void _sendOneLine(SequencerModel model, String value) async {
    var hasError = false;
    //  Process the call
    if (!(model.loadOneCall(value))) {
      hasError = true;
    }
    //  Erase it from the the text field, unless there's an error
    //  that the user might want to fix
    if (!hasError)
      textFieldController.clear();
    //  And get the focus back for the next call
    //  Android needs a double postpone
    later(() {
      later((){
        focusNode.requestFocus();
      });
    });
  }

}

/// Helpers for choosing which candidate text to show or split.
class MatchingText {
  /// The candidate with the most recognized words, earliest first on ties.
  static String best(List<String> candidates, VoiceCallMatcher matcher) {
    var best = candidates.isEmpty ? '' : candidates.first;
    var bestScore = -1.0;
    for (var c in candidates) {
      final s = matcher.vocabularyScore(c);
      if (s > bestScore) { best = c; bestScore = s; }
    }
    return best;
  }
}


class SequencerUndoButton extends fm.StatelessWidget {
  @override
  fm.Widget build(fm.BuildContext context) {
    final model = pp.Provider.of<SequencerModel>(context,listen: false);
    return fm.Expanded(
        child: Button('Undo',onPressed: () {
          model.undoLastCall();
        })
    );
  }
}


class SequencerResetButton extends fm.StatelessWidget {
  @override
  fm.Widget build(fm.BuildContext context) {
    final model = pp.Provider.of<SequencerModel>(context,listen: false);
    return fm.Expanded(
        child: Button('Reset',onPressed: () {
          model.reset();
        })
    );
  }
}

class SequencerCopyButton extends fm.StatelessWidget {
  @override
  fm.Widget build(fm.BuildContext context) {
    final model = pp.Provider.of<SequencerModel>(context,listen: false);
    return fm.Expanded(
        child: Button('Copy',onPressed: () {
          model.copy();
          final count = model.calls.length;
          final countText = count == 1 ? '1 call' : '$count calls';
          fm.ScaffoldMessenger.of(context).showSnackBar(fm.SnackBar(
              backgroundColor: Color.BLUE,
              duration: Duration(seconds: 2),
              content: fm.Text('$countText copied to Clipboard.',
                  style: GoogleFonts.roboto(fontSize: 20))
          ));
        })
    );
  }
}

class SequencerPasteButton extends fm.StatelessWidget {

  Future<void> pasteDialog(fm.BuildContext context, String text) async {
    final model = pp.Provider.of<SequencerModel>(context,listen: false);
    final controller = fm.TextEditingController()..text = text;
    final here = text.isBlank ? ' Here' :  '';
    await fm.showDialog(context: context, builder: (ctx) =>
        fm.AlertDialog(
          title: fm.Text('Paste Sequence$here'),
          content: fm.TextField(
            controller: controller,
            maxLines: null,
          ),
          actions: [
            fm.TextButton(onPressed: () {
              fm.Navigator.of(context).pop();
              model.paste(controller.text);
            }, child: fm.Text('OK')),
            fm.TextButton(onPressed: () {
              fm.Navigator.of(context).pop();
            }, child: fm.Text('Cancel'))
          ],
        ));
  }

  @override
  fm.Widget build(fm.BuildContext context) {
    return fm.Expanded(
        child: Button('Paste',onPressed: () {
          //  Show the calls to paste
          //  and let the user confirm and edit
          fs.Clipboard.getData('text/plain').then((value) async {
            if (value is fs.ClipboardData) {
              await pasteDialog(context, value.text ?? '');
            }
            else  //  Sometimes Firefox goes here
              await pasteDialog(context, '');
          },
              //  Firefox does not support Clipboard, so let the user paste with ^V
              onError: (Object obj) async {
                await pasteDialog(context, '');
              }
          );
        })
    );
  }
}

class _OneLine extends fm.StatelessWidget {
  final String name;
  final String level;
  _OneLine(this.name,[this.level='']);

  @override
  fm.Widget build(fm.BuildContext context) => fm.Row(
    children: [
      fm.Flexible(
        child: fm.Container(
            alignment: fm.Alignment.centerLeft,
            padding: fm.EdgeInsets.only(left: 20.0),
            child: AutoSizeText(name, style: fm.TextStyle(fontSize: 20))
        ),
      ),
      fm.Container(
          alignment: fm.Alignment.topRight,
          padding: fm.EdgeInsets.only(top:2,right:2),
          child: fm.Text(level)
      )
    ],
  );
}
