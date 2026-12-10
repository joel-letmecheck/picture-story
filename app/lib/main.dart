import 'package:flutter/material.dart';
import 'landing_screen.dart';

const kCanvas = Color(0xFF141414);
const kCanvasRaised = Color(0xFF181818);
const kAccent = Color(0xFFE50914);
const kText = Color(0xFFE5E5E5);
const kTextDim = Color(0xFFB3B3B3);

void main() => runApp(const PictureStoryApp());

class PictureStoryApp extends StatelessWidget {
  const PictureStoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Picture Story',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kCanvas,
        colorScheme: const ColorScheme.dark(
          primary: kAccent,
          onPrimary: Colors.white,
          surface: kCanvas,
          onSurface: kText,
          surfaceVariant: kCanvasRaised,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kCanvas,
          foregroundColor: kText,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: kAccent,
          selectionColor: Color(0x66E50914),
          selectionHandleColor: kAccent,
        ),
        scrollbarTheme: ScrollbarThemeData(
          thumbVisibility: MaterialStateProperty.all(false),
          thickness: MaterialStateProperty.all(6),
          thumbColor: MaterialStateProperty.all(const Color(0xFF6B6B6B)),
          radius: const Radius.circular(3),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: kAccent,
          thumbColor: kAccent,
          inactiveTrackColor: Color(0xFF4D4D4D),
          overlayColor: Color(0x33E50914),
        ),
        chipTheme: const ChipThemeData(
          backgroundColor: Colors.transparent,
          selectedColor: kAccent,
          labelStyle: TextStyle(color: kText),
          side: BorderSide(color: Color(0xFF4D4D4D)),
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: kCanvasRaised,
          contentTextStyle: TextStyle(color: kText),
        ),
        progressIndicatorTheme:
            const ProgressIndicatorThemeData(color: kAccent),
      ),
      home: const LandingScreen(),
    );
  }
}

/// Netflix-style condensed wordmark.
class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) {
    return Text(
      'PICTURE STORY',
      softWrap: false,
      overflow: TextOverflow.visible,
      style: TextStyle(
        fontFamily: 'BebasNeue',
        fontSize: size,
        letterSpacing: size * 0.06,
        color: kAccent,
        height: 1,
      ),
    );
  }
}
