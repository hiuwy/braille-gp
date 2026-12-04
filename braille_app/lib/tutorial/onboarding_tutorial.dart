import 'package:material_ui/material_ui.dart';
import 'package:introduction_screen/introduction_screen.dart';

class OnboardingScreen extends StatelessWidget {
  final VoidCallback onDone;

  const OnboardingScreen({
    super.key,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return IntroductionScreen(
      pages: [
        PageViewModel(
          title: 'Welcome to Braille App!',
          body: 'Learn Braille and explore everything the app has to offer.',
          image: const Icon(
            Icons.waving_hand,
            size: 100,
          ),
        ),
        PageViewModel(
          title: 'Library',
          body: 'Browse your library and access your available Braille content.',
          image: const Icon(
            Icons.library_books,
            size: 100,
          ),
        ),
        PageViewModel(
          title: 'Learn',
          body: 'Practice and improve your Braille reading skills.',
          image: const Icon(
            Icons.school,
            size: 100,
          ),
        ),
        PageViewModel(
          title: 'Settings',
          body: 'Customize accessibility, text size, themes and other settings.',
          image: const Icon(
            Icons.settings,
            size: 100,
          ),
        ),
      ],
      onDone: onDone,
      onSkip: onDone,
      showSkipButton: true,
      skip: const Text('Skip'),
      next: const Icon(Icons.arrow_forward),
      done: const Text(
        'Get started',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      dotsDecorator: const DotsDecorator(
        activeColor: Colors.blue,
      ),
    );
  }
}