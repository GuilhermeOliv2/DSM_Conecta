import 'package:material_ui/material_ui.dart';

const vermelho = Color(0xFFAA0000);
const vinho = Color(0xFF610C14);
const fundoRosado = Color(0xFFF9EAE8);

ThemeData temaDsm() => ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: vermelho, primary: vermelho),
  scaffoldBackgroundColor: fundoRosado,
  appBarTheme: const AppBarTheme(backgroundColor: Colors.white),
);
