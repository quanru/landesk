import 'package:flutter/material.dart';

BoxDecoration virtualKeyStyle(bool pressed,
        {double opacity = .68, BorderRadius? corners}) =>
    BoxDecoration(
      borderRadius: corners ?? BorderRadius.circular(14),
      color: pressed
          ? const Color(0xe6007aff)
          : const Color(0xff242428).withValues(alpha: opacity),
      border: Border.all(color: Colors.white24, width: .6),
    );

const virtualKeyLabel =
    TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500);
