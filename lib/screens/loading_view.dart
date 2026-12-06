import 'package:flutter/material.dart';

import '../services/services.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/owl_loader.dart';

/// Makes sure the word list is loaded before showing a screen.
class WordsLoader extends StatefulWidget {
  const WordsLoader({super.key, required this.builder, this.refresh = false});

  final WidgetBuilder builder;
  final bool refresh;

  @override
  State<WordsLoader> createState() => _WordsLoaderState();
}

class _WordsLoaderState extends State<WordsLoader> {
  late Future<void> _future = Services.words.load(force: widget.refresh);

  @override
  Widget build(BuildContext context) {
    if (!widget.refresh && Services.words.isLoaded) return widget.builder(context);
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: OwlLoader(message: 'Getting the words ready…')));
        }
        if (snap.hasError || !Services.words.isLoaded) {
          return IgiyaPage(children: [
            const TopBar(title: 'Oops!'),
            Text('Something went wrong while loading the words.\n${snap.error ?? ''}', style: AppText.body(20, color: AppColors.redDark)),
            BigButton(label: 'Try again', onPressed: () => setState(() {
                  _future = Services.words.load(force: true);
                })),
          ]);
        }
        return widget.builder(context);
      },
    );
  }
}
