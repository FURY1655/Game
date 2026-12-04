import 'package:flutter/material.dart';

const Color gold = Color(0xFFC9A24B);
const Color goldLight = Color(0xFFF1D88A);
const Color goldDark = Color(0xFF8E6A22);
const Color ivory = Color(0xFFF6F2E7);
const Color ink = Color(0xFF0B0B0B);

const LinearGradient goldGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [goldLight, gold, goldDark],
);
