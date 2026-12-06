import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/say_it_screen.dart';
import '../services/services.dart';
import '../theme/app_theme.dart';
import 'owl.dart';
import 'owl_chat.dart';

/// Giya, the iGiya owl: a silent guide, a buddy and a little chatbot. She never speaks; her messages type themselves.
///
///   * She is always on the learner's screens, hovering small in a bottom corner (left at first; the learner can
///     drag her to the other side or higher). She is hidden on the Welcome page, on the Teacher Dashboard and while
///     a dialog is open.
///   * **Tap her: "Ask Giya"**: a chat where learners tap a place (Word Map, Quizzes, Settings …) and she takes
///     them there, or type a question: what a Pangasinan word means, how to get coins, their streak ([OwlBrain]).
///   * **Tips** ([once], [show]): she flies up, and a message with the learner's nickname types itself. "Got it!"
///     sends her back to her corner; each [once] tip shows once per learner.
///   * **Cheers:** a hello in every game ([buddy]) and a short reaction to each answer ("Almost, Ana! Try it once
///     more." / "Maong!"). Tips and cheers can be turned off ("No more tips", Settings → Me); Giya stays to help.
///   * With animations off (basic tablets) she doesn't fly: she just appears.
class OwlGuide {
  OwlGuide._();

  static GlobalKey<NavigatorState>? _navigator;
  static final _ctrl = _OwlController();

  /// main.dart: the app's navigator, so Giya can take learners places (and react to answers).
  static void attach(GlobalKey<NavigatorState> navigator) {
    _navigator = navigator;
    Services.game.answered.addListener(_onAnswer);
  }

  /// Giya on top of every screen (main.dart puts it above the Navigator).
  static Widget layer() => _OwlHost(controller: _ctrl);

  /// The learner's first name, for the messages.
  static String get name => (Services.session.student?.name ?? '').split(' ').first;

  static bool get _tips => Services.game.guideOn && Services.session.student != null;

  /// Shows the tip [tip] once per learner (nothing when tips are off or it was seen).
  static void once(BuildContext context, String tip, String message, {Duration delay = const Duration(milliseconds: 600)}) {
    if (!_tips || Services.game.seen(tip)) return;
    Future.delayed(delay, () {
      if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (!_tips || Services.game.seen(tip)) return;
      show(context, message, tip: tip);
    });
  }

  /// A tip now, with "Got it!" (then she goes back to her corner).
  static void show(BuildContext context, String message, {String? tip}) {
    if (!_tips) return;
    if (_ctrl.mode != _Mode.chat) _ctrl.tip(message, tip: tip);
  }

  /// A game screen opened: Giya cheers the learner on.
  static void buddy({String? hello}) {
    if (!_tips) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_tips && _ctrl.mode == _Mode.docked) _ctrl.say(hello ?? _pick(_hello), delay: const Duration(milliseconds: 500));
    });
  }

  /// A short message from Giya in her corner (e.g. "Level 5 is still locked").
  static void say(String message) {
    if (Services.session.student != null && _ctrl.mode == _Mode.docked) _ctrl.say(message);
  }

  /// Keeps Giya off a screen that has its own owl (the opening e-jeep).
  static void away(bool away) {
    _ctrl.away = away;
    _ctrl.refresh();
  }

  /// Back to her corner (closes a tip or the chat), e.g. when the learner logs out.
  static void hide() => _ctrl.home();

  /// main.dart's navigator observer: a new screen ([popupDelta] 0) or a dialog opening (+1) / closing (-1).
  static void routeChanged({int popupDelta = 0}) {
    _ctrl.popups = math.max(0, _ctrl.popups + popupDelta);
    if (popupDelta == 0) _ctrl.home();
    _ctrl.refresh();
  }

  /// Opens a place from the chat (from Home, so Back always leads home).
  static void _goTo(OwlPlace place) {
    final nav = _navigator?.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    final build = place.build;
    if (build != null) nav.push(MaterialPageRoute(builder: (_) => build()));
  }

  static void _sayIt(Word word) {
    final nav = _navigator?.currentState;
    if (nav == null) return;
    _ctrl.home();
    nav.push(MaterialPageRoute(builder: (_) => SayItScreen(singleWord: Services.words.activityFor(word) == 'sayIt' ? word : null)));
  }

  // ---------------------------------------------------------------- reactions

  static int _rightInARow = 0;

  static void _onAnswer() {
    final correct = Services.game.answered.value?.correct;
    if (correct == null || !_tips) return;
    _rightInARow = correct ? _rightInARow + 1 : 0;
    final message = !correct
        ? _pick(_almost)
        : (_rightInARow > 0 && _rightInARow % 3 == 0 ? _pick(_streak) : _pick(_yay));
    if (_ctrl.mode == _Mode.docked) _ctrl.say(message, happy: correct);
  }

  static final _random = math.Random();

  static String _pick(List<String Function(String)> list) {
    final n = name.isEmpty ? 'friend' : name;
    return list[_random.nextInt(list.length)](n);
  }

  static final List<String Function(String)> _almost = [
    (n) => 'Almost, $n! Try it once more.',
    (n) => 'So close! You can do it, $n.',
    (n) => 'That’s okay! Listen again and try.',
    (n) => 'Nice try, $n! One more time.',
    (n) => 'Don’t worry, $n. I’m right here!',
  ];
  static final List<String Function(String)> _yay = [
    (n) => 'Maong! You got it, $n!',
    (n) => 'Galing! Keep going!',
    (n) => 'Yes! That’s right! 🎉',
    (n) => 'Wow, $n! You’re learning fast!',
    (n) => 'Super! I’m so proud of you!',
  ];
  static final List<String Function(String)> _streak = [
    (n) => 'Three in a row, $n! You’re on fire! 🔥',
    (n) => 'Combo! You’re a Pangasinan star! ⭐',
  ];
  static final List<String Function(String)> _hello = [
    (n) => 'Let’s play, $n! I’m right here.',
    (n) => 'New game! You can do it, $n!',
    (n) => 'Ready, $n? Let’s go!',
  ];
}

enum _Mode { tip, docked, chat }

class _ChatLine {
  _ChatLine(this.fromGiya, this.text, {this.word, this.suggest});

  final bool fromGiya;
  final String text;
  final Word? word;
  final OwlPlace? suggest;
}

class _OwlController extends ChangeNotifier {
  _Mode mode = _Mode.docked;
  String message = '';
  String? tipKey;
  bool happy = true;
  int popups = 0;
  bool away = false;

  /// A short message from her corner.
  String? quick;
  int serial = 0; // goes up with each new message (restarts the typing)
  Timer? _quickTimer;
  bool _hintShown = false;

  final chat = <_ChatLine>[];
  OwlPlace? recommendation;

  void choose(OwlPlace place) {
    home();
    OwlGuide._goTo(place);
  }

  void refresh() => notifyListeners();

  void tip(String text, {String? tip}) {
    _quickTimer?.cancel();
    quick = null;
    Services.audio.owl();
    mode = _Mode.tip;
    message = text;
    tipKey = tip;
    serial++;
    notifyListeners();
  }

  /// Back to her corner.
  void home() {
    if (mode == _Mode.tip && tipKey != null) Services.game.markSeen(tipKey!);
    tipKey = null;
    if (mode == _Mode.docked) return;
    final wasTip = mode == _Mode.tip;
    mode = _Mode.docked;
    notifyListeners();
    // The first time she settles in her corner: tell the learner she can help.
    if (wasTip && !_hintShown) {
      _hintShown = true;
      say('Tap me if you need help! 🦉', delay: const Duration(milliseconds: 1400));
    }
  }

  void openChat() {
    _quickTimer?.cancel();
    quick = null;
    if (chat.isEmpty) chat.add(_ChatLine(true, OwlBrain.greeting()));
    if (mode == _Mode.tip && message.isNotEmpty) chat.add(_ChatLine(true, message));
    recommendation ??= OwlPlace.all.first;
    if (mode == _Mode.tip && tipKey != null) Services.game.markSeen(tipKey!);
    tipKey = null;
    mode = _Mode.chat;
    notifyListeners();
  }

  void ask(String text) {
    chat.add(_ChatLine(false, text));
    final reply = OwlBrain.answer(text);
    chat.add(_ChatLine(true, reply.text, word: reply.word, suggest: reply.suggest ?? reply.go));
    recommendation = reply.suggest ?? reply.go ?? recommendation;
    Services.audio.owl();
    while (chat.length > 40) {
      chat.removeAt(0);
    }
    notifyListeners();

  }

  void say(String text, {bool happy = true, Duration delay = Duration.zero}) {
    _quickTimer?.cancel();
    void go() {
      if (mode != _Mode.docked) return;
      Services.audio.owl();
      quick = text;
      this.happy = happy;
      serial++;
      notifyListeners();
      _quickTimer = Timer(Duration(milliseconds: 1800 + text.length * 40), () {
        quick = null;
        notifyListeners();
      });
    }

    if (delay == Duration.zero) {
      go();
    } else {
      _quickTimer = Timer(delay, go);
    }
  }
}

class _OwlHost extends StatelessWidget {
  const _OwlHost({required this.controller});

  final _OwlController controller;

  // Its own Overlay, so the chat's text field works above the app's screens.
  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [OverlayEntry(builder: (_) => _OwlLayer(controller: controller))]);
}

class _OwlLayer extends StatefulWidget {
  const _OwlLayer({required this.controller});

  final _OwlController controller;

  @override
  State<_OwlLayer> createState() => _OwlLayerState();
}

class _OwlLayerState extends State<_OwlLayer> with TickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  late final _hover = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final _wings = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  final _input = TextEditingController();
  final _chatScroll = ScrollController();
  Timer? _typer;
  int _shown = 0;
  int _serial = -1;

  // Flight from [_from] to [_to]; [_to] null: not on screen (she flies in from the side next time).
  Rect? _from;
  Rect? _to;

  // The learner dragging her somewhere else, and where she was let go.
  Offset? _drag;
  Offset? _placed;
  String? _learner;

  _OwlController get c => widget.controller;
  bool get _animate => AppLook.animations;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
    Services.session.addListener(_changed);
    Services.game.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
    if (_animate) {
      _hover.repeat(reverse: true);
      _wings.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    Services.session.removeListener(_changed);
    Services.game.removeListener(_changed);
    _typer?.cancel();
    _move.dispose();
    _hover.dispose();
    _wings.dispose();
    _hop.dispose();
    _input.dispose();
    _chatScroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final learner = Services.session.student?.id.toString();
    if (_learner != learner) {
      _learner = learner;
      _placed = null;
      _drag = null;
      c.chat.clear();
      c.recommendation = null;
      _input.clear();
    }
    if (c.serial != _serial) {
      _serial = c.serial;
      _startTyping(c.mode == _Mode.tip ? c.message : (c.quick ?? ''));
      if (c.mode == _Mode.docked && c.quick != null && _animate) _hop.forward(from: 0);
    }
    setState(() {});
    if (c.mode == _Mode.chat) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_chatScroll.hasClients) _chatScroll.jumpTo(_chatScroll.position.maxScrollExtent);
      });
    }
  }

  void _startTyping(String text) {
    _typer?.cancel();
    if (!_animate) {
      _shown = text.length;
      return;
    }
    _shown = 0;
    _typer = Timer.periodic(const Duration(milliseconds: 32), (t) {
      if (!mounted) return t.cancel();
      if (_move.isAnimating) return; // typing starts when she has arrived
      setState(() => _shown = math.min(_shown + 1, text.length));
      if (_shown >= text.length) t.cancel();
    });
  }

  void _skipTyping() {
    _typer?.cancel();
    setState(() => _shown = 1 << 20);
  }

  bool get _visible {
    final s = Services.session;
    return s.student != null && s.admin == null && c.popups == 0 && !c.away;
  }

  // Leave space for the bottom controls. Keep the owl's full wings inside the safe area.
  Rect _owlBounds(Size size, EdgeInsets pad, double side) {
    final left = pad.left + side * 0.3 + 6;
    final top = pad.top + 8;
    return Rect.fromLTRB(left, top,
        math.max(left, size.width - pad.right - side * 1.3 - 6),
        math.max(top, size.height - pad.bottom - side - 88));
  }

  Offset _clampOwl(Offset point, Rect bounds) => Offset(
        point.dx.clamp(bounds.left, bounds.right).toDouble(),
        point.dy.clamp(bounds.top, bounds.bottom).toDouble(),
      );

  Rect _target(Size screen, EdgeInsets pad) {
    final side = screen.width < 600 ? 48.0 : 56.0;
    final bounds = _owlBounds(screen, pad, side);
    final point = _clampOwl(_placed ?? Offset(
      Services.game.owlRight ? bounds.right : bounds.left,
      bounds.bottom - bounds.height * Services.game.owlLift,
    ), bounds);
    return Rect.fromLTWH(point.dx, point.dy, side, side);
  }

  void _dragEnd() {
    if (_drag == null) return;
    setState(() {
      _placed = _drag;
      _drag = null;
      if (_to != null) {
        _from = _to = Rect.fromLTWH(_placed!.dx, _placed!.dy, _to!.width, _to!.height);
        _move.value = 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = mq.size;
    if (!_visible) {
      _drag = null;
      _to = null; // fly in again next time
      return const SizedBox.shrink();
    }
    final target = _target(size, mq.padding);
    if (_drag == null && (_to == null || (_to!.topLeft - target.topLeft).distance > 1 || _to!.width != target.width)) {
      final right = Services.game.owlRight;
      final Rect current;
      if (_to == null) {
        current = Rect.fromLTWH(right ? size.width + 20 : -target.width * 1.8, target.top - 60, target.width, target.height);
      } else if (_move.isAnimating) {
        current = Rect.lerp(_from, _to, Curves.easeOutCubic.transform(_move.value))!;
      } else {
        current = _to!;
      }
      _from = current;
      _to = target;
      if (_animate) {
        _move.forward(from: 0);
      } else {
        _move.value = 1;
      }
    }
    return AnimatedBuilder(
      animation: Listenable.merge([_move, _hover, _wings, _hop]),
      builder: (context, _) => _paint(size, mq),
    );
  }

  Widget _paint(Size size, MediaQueryData mq) {
    final t = Curves.easeOutCubic.transform(_move.value);
    final r = _drag != null ? Rect.fromLTWH(_drag!.dx, _drag!.dy, _to!.width, _to!.height) : Rect.lerp(_from, _to, t)!;
    final flying = _move.isAnimating && _drag == null;
    final wave = flying ? math.sin(_move.value * math.pi * 3) * 26 * (1 - t) : 0.0;
    final bob = _animate && _drag == null && c.mode == _Mode.docked && _placed == null ? -7 * Curves.easeInOut.transform(_hover.value) : 0.0;
    final hop = _animate && c.mode == _Mode.docked ? -14 * math.sin(_hop.value * math.pi) : 0.0;
    final flap = _animate ? (_wings.value - 0.5) * (flying || _drag != null ? 1.0 : 0.6) : 0.0;
    final x = r.left;
    final y = r.top + wave + bob + hop;
    final arrived = !flying && _drag == null;
    final mode = c.mode;
    final onRight = x + r.width / 2 > size.width / 2;
    final owlLeft = x - r.width * 0.3;
    final owlRightEdge = owlLeft + r.width * 1.6;
    final text = mode == _Mode.tip ? c.message : (c.quick ?? '');
    final typing = _shown < text.length;
    final bubbleWidth = math.min((onRight ? owlLeft : size.width - owlRightEdge) - 14, mode == _Mode.tip ? 460.0 : 320.0);

    Widget? bubble;
    if (arrived && (mode == _Mode.tip ? size.width >= 600 : mode == _Mode.docked) && text.isNotEmpty && bubbleWidth > 120) {
      final shown = text.substring(0, math.min(_shown, text.length));
      bubble = mode == _Mode.tip
          ? _TipBubble(
              text: shown,
              fullText: text,
              typing: typing,
              onTap: typing ? _skipTyping : null,
              onDone: c.home,
              onNoMore: () {
                Services.game.setGuideOn(false);
                c.home();
              },
            )
          : IgnorePointer(child: _QuickBubble(text: shown, happy: c.happy, onRight: onRight));
    }
    final safeTop = mq.padding.top + 8;
    final safeBottom = math.max(safeTop, size.height - math.max(mq.padding.bottom, mq.viewInsets.bottom) - 8);
    final safeHeight = safeBottom - safeTop;
    final safeLeft = mq.padding.left + 8;
    final safeRight = size.width - mq.padding.right - 8;
    final chatWidth = math.min(safeRight - safeLeft, 420.0);
    final above = (y - 8 - safeTop).clamp(0.0, safeHeight).toDouble();
    final belowTop = (y + r.height + 8).clamp(safeTop, safeBottom).toDouble();
    final below = safeBottom - belowTop;
    final useAbove = above >= below;
    final chatHeight = math.min(440.0, math.max(above, below));
    final chatLeft = (onRight ? owlRightEdge - chatWidth : owlLeft)
        .clamp(safeLeft, math.max(safeLeft, safeRight - chatWidth)).toDouble();
    final owlBounds = _owlBounds(size, mq.padding, r.width);
    return Stack(
      children: [
        if (bubble != null)
          Positioned(
            left: onRight ? null : owlRightEdge + 2,
            right: onRight ? size.width - owlLeft + 2 : null,
            bottom: size.height - (mode == _Mode.docked ? y + r.height * 0.55 : y + 40),
            width: bubbleWidth,
            child: bubble,
          ),
        if (mode == _Mode.chat && chatWidth > 0 && chatHeight >= 80)
          Positioned(
            left: chatLeft,
            top: useAbove ? safeTop + above - chatHeight : belowTop,
            width: chatWidth,
            height: chatHeight,
            child: _chatPanel(),
          ),
        Positioned(
          left: owlLeft,
          top: y,
          child: GestureDetector(
            onTap: () {
              if (mode == _Mode.chat) {
                c.home();
              } else {
                c.openChat();
              }
            },
            onPanStart: (_) => setState(() => _drag = _clampOwl(Offset(x, y), owlBounds)),
            onPanUpdate: (event) {
              final drag = _drag;
              if (drag == null) return;
              setState(() => _drag = _clampOwl(drag + event.delta, owlBounds));
            },
            onPanEnd: (_) => _dragEnd(),
            onPanCancel: _dragEnd,
            child: Semantics(
              button: true,
              label: 'Ask Giya',
              child: WingedOwl(size: r.width, flap: flap, tilt: flying ? (onRight ? -0.12 : 0.12) : 0),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- "Ask Giya"

  Widget _chatPanel() {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final recommended = c.recommendation;
    final places = OwlPlace.all.where((place) => place != recommended);
    void send() {
      final q = _input.text.trim();
      if (q.isEmpty) return;
      _input.clear();
      c.ask(q);
    }

    return Material(
      color: AppColors.card,
      elevation: 10,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, bounds) {
        final short = bounds.maxHeight < 240;
        final messages = [
          if (recommended != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilledButton(
                onPressed: () => c.choose(recommended),
                child: Text('Recommended: ${recommended.label}'),
              ),
            ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final place in places)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Opacity(
                      opacity: recommended == null ? 1 : 0.65,
                      child: ActionChip(
                        label: Text('${place.emoji} ${place.label}'),
                        onPressed: () => c.choose(place),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ];
        final header = Row(children: [
          const SizedBox(width: 12),
          Expanded(child: Text('Ask Giya', style: AppText.display(22))),
          IconButton(onPressed: c.home, tooltip: 'Close chat', icon: const Icon(Icons.close_rounded)),
        ]);
        final composer =
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => send(),
                    maxLength: 80,
                    style: AppText.body(narrow ? 16 : 18),
                    decoration: InputDecoration(
                      counterText: '',
                      isDense: true,
                      hintText: 'Ask me something…',
                      filled: true,
                      fillColor: AppColors.field,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: AppColors.line)),
                    ),
                  ),
                ),
                IconButton(onPressed: send, tooltip: 'Send', icon: const Icon(Icons.send_rounded, color: AppColors.teal, size: 30)),
              ],
            ),
          );
        if (short) {
          return ListView(padding: const EdgeInsets.all(8), children: [header, ...messages, composer, for (final line in c.chat) _chatLine(line)]);
        }
        return Column(children: [
          header,
          ...messages,
          Expanded(child: ListView(
            controller: _chatScroll,
            padding: const EdgeInsets.all(8),
            children: [for (final line in c.chat) _chatLine(line)],
          )),
          composer,
        ]);
      }),
    );
  }

  Widget _chatLine(_ChatLine line) {
    final mine = !line.fromGiya;
    final word = line.word;
    final place = line.suggest;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: mine ? AppColors.tealLight : AppColors.cream,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(line.text, style: AppText.body(16, weight: FontWeight.w700)),
            if (word != null || place != null)
              Wrap(
                spacing: 6,
                children: [
                  if (word != null) ...[
                    TextButton.icon(
                      onPressed: () => Services.audio.speak(word),
                      icon: const Icon(Icons.volume_up_rounded, color: AppColors.orange),
                      label: const Text('Listen'),
                    ),
                    TextButton.icon(
                      onPressed: () => OwlGuide._sayIt(word),
                      icon: const Icon(Icons.mic_rounded, color: AppColors.pink),
                      label: const Text('Say it'),
                    ),
                  ],
                  if (place != null)
                    TextButton(
                      onPressed: () {
                        c.home();
                        OwlGuide._goTo(place);
                      },
                      child: Text('${place.emoji} Go to ${place.label}'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The owl with two flapping wings behind her (also used by the loading animation and the Welcome page).
class WingedOwl extends StatelessWidget {
  const WingedOwl({super.key, required this.size, this.flap = 0, this.tilt = 0});

  final double size;

  /// -0.5 … 0.5: how far the wings are up or down.
  final double flap;

  /// Leaning into the flight (radians).
  final double tilt;

  @override
  Widget build(BuildContext context) {
    Widget wing(bool left) => Transform.rotate(
          angle: left ? -0.5 - flap : 0.5 + flap,
          alignment: left ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: size * 0.42,
            height: size * 0.26,
            decoration: BoxDecoration(
              color: const Color(0xFF8A5530),
              borderRadius: BorderRadius.circular(size),
              border: Border.all(color: const Color(0xFF6E4223), width: 2),
            ),
          ),
        );
    return Semantics(
      label: 'Giya the owl',
      child: Transform.rotate(
        angle: tilt,
        child: SizedBox(
          width: size * 1.6,
          height: size * 1.05,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(left: 0, top: size * 0.32, child: wing(true)),
              Positioned(right: 0, top: size * 0.32, child: wing(false)),
              Owl(size: size),
            ],
          ),
        ),
      ),
    );
  }
}

/// Giya's short message from her corner (never blocks a tap).
class _QuickBubble extends StatelessWidget {
  const _QuickBubble({required this.text, required this.happy, required this.onRight});

  final String text;
  final bool happy;
  final bool onRight;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    const big = Radius.circular(20);
    const small = Radius.circular(4);
    return Align(
      alignment: onRight ? Alignment.bottomRight : Alignment.bottomLeft,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: happy ? AppColors.card : AppColors.yellowLight,
            borderRadius: BorderRadius.only(topLeft: big, topRight: big, bottomRight: onRight ? small : big, bottomLeft: onRight ? big : small),
            border: Border.all(color: happy ? AppColors.green : AppColors.yellow, width: 3),
            boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 12, offset: Offset(0, 5))],
          ),
          child: Text(text.isEmpty ? ' ' : text, style: AppText.body(narrow ? 16 : 18, weight: FontWeight.w800)),
        ),
      ),
    );
  }
}

class _TipBubble extends StatelessWidget {
  const _TipBubble({
    required this.text,
    required this.fullText,
    required this.typing,
    required this.onTap,
    required this.onDone,
    required this.onNoMore,
  });

  final String text;
  final String fullText;
  final bool typing;
  final VoidCallback? onTap;
  final VoidCallback onDone;
  final VoidCallback onNoMore;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final style = AppText.body(narrow ? 18 : 21);
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 14, 18, narrow ? 8 : 10),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.yellow, width: 4),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The full text keeps its room while it types, so the bubble doesn't grow line by line.
              Semantics(
                liveRegion: true,
                label: fullText,
                child: ExcludeSemantics(
                  child: Stack(
                    children: [
                      Opacity(opacity: 0, child: Text(fullText, style: style)),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: text),
                          if (typing) const TextSpan(text: '▍', style: TextStyle(color: AppColors.teal)),
                        ]),
                        style: style,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: onNoMore,
                    child: Text('No more tips', style: AppText.body(15, color: AppColors.muted, weight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.teal, shape: const StadiumBorder()),
                    onPressed: onDone,
                    child: Text('Got it!', style: AppText.body(17, color: Colors.white, weight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
