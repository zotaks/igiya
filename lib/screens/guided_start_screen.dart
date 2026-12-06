import 'package:flutter/material.dart';
import '../widgets/common.dart';
import '../theme/app_theme.dart';
import 'topics_screen.dart';
import 'activities_screen.dart';
import 'word_map_screen.dart';

/// A replayable orientation inspired by the supplied welcome and choice screens.
class GuidedStartScreen extends StatefulWidget {
  const GuidedStartScreen({super.key});
  @override
  State<GuidedStartScreen> createState() => _GuidedStartScreenState();
}
class _GuidedStartScreenState extends State<GuidedStartScreen> {
  int _step = 0;
  int? _choice;
  @override
  Widget build(BuildContext context) => IgiyaPage(children: [
    TopBar(title: 'Learn with Giya', trailing: Text('${_step + 1} / 3')),
    LinearProgressIndicator(value: (_step + 1) / 3, color: AppColors.purple),
    GiyaGuide(message: [
      'Hello! I’m Giya. Let’s discover Pangasinan words together.',
      'Look at the word, hear its example, then practise. Hold the microphone to speak and release to check.',
      'How would you like to begin today? You can try the other activities any time.',
    ][_step]),
    if (_step == 0) ...[
      Text('A little practice, one word at a time', style: AppText.display(30), textAlign: TextAlign.center),
      Text('Explore pictures and meanings, listen carefully, and try again whenever you need.', style: AppText.body(20), textAlign: TextAlign.center),
    ],
    if (_step == 1) ...[
      const ListTile(leading: Icon(Icons.visibility_rounded), title: Text('Look and understand'), subtitle: Text('Meet the words before starting a map lesson.')),
      const ListTile(leading: Icon(Icons.headphones_rounded), title: Text('Listen and repeat'), subtitle: Text('Replay the example. Ask a teacher if it sounds different.')),
      const ListTile(leading: Icon(Icons.mic_rounded), title: Text('Hold, speak, release'), subtitle: Text('Wait for Correct or Try Again. A retry is part of practice.')),
    ],
    if (_step == 2)
      for (var i = 0; i < 3; i++)
        Card(child: ListTile(
          selected: _choice == i, selectedTileColor: AppColors.purpleLight,
          leading: Icon([Icons.menu_book_rounded, Icons.extension_rounded, Icons.route_rounded][i]),
          title: Text(['Explore word cards', 'Try the activities', 'Follow the Word Map'][i]),
          trailing: Icon(_choice == i ? Icons.check_circle : Icons.circle_outlined),
          onTap: () => setState(() => _choice = i),
        )),
    BigButton(label: _step < 2 ? 'Continue' : 'Let’s begin', color: AppColors.purple, edge: AppColors.purpleDark,
      textColor: Colors.white, onPressed: _step == 2 && _choice == null ? null : () {
        if (_step < 2) { setState(() => _step++); return; }
        final Widget destination = [const TopicsScreen(), const ActivitiesScreen(), const WordMapScreen()][_choice!];
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => destination));
      }),
    if (_step > 0) TextButton(onPressed: () => setState(() => _step--), child: const Text('Previous')),
  ]);
}
